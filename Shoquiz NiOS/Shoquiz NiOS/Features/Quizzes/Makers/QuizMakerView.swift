//
//  QuizMakerView.swift
//  QuizMakerView
//

import SwiftUI
import UIKit
import CoreText
import UniformTypeIdentifiers

// MARK: - Export models

private struct ExportQuizData: Codable {
    var title: String
    var questions: [String: ExportQuestion]
    /// When true, the player pulls wrong answers for 2choice questions
    /// from the other 2choice questions' correct answers.
    var reuseanswers: Bool? = nil
    var customQuestionFormats: [CustomQuestionFormat]? = nil
    var questionFormatIndex: String? = nil
    var questionFormatIndexURL: String? = nil
    var customQuestionFormatFiles: [String: String]? = nil
}

private struct ExportQuestion: Codable {
    var type: [String]
    var prompts: [String]
    var answers: [String]?
    var checkanswers: [String]?
    var wronganswers: [String]?

    // Fill in the blank
    var start: [String]?
    var blank: [String]?
    var end: [String]?

    // HTML code question
    var refrence: [String]?

    // Audio / video attachment (base64 inside the quiz file)
    var media: QuestionMedia?
    var group: String?
    var order: Int?   // keeps question order, since the file is a dictionary
    var customFormatID: String? = nil
    var customPlacements: [QuestionPlacement]? = nil
}

private struct HTMLQuizData: Codable {
    var title: String
    var questions: [ExportQuestion]
}

// Used for reading files back in.
private struct ImportQuizData: Codable {
    var title: String?
    var questions: [String: ExportQuestion]
    var reuseanswers: Bool?
    var customQuestionFormats: [CustomQuestionFormat]?
    var questionFormatIndex: String?
    var questionFormatIndexURL: String?
    var customQuestionFormatFiles: [String: String]?
}

// MARK: - Draft question type

private enum DraftQuestionType: String, CaseIterable, Identifiable {
    case typed = "typed"
    case twoChoice = "2choice"
    case explain = "explain"
    case blank = "blank"
    case html = "html"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .typed:     return "Typed"
        case .twoChoice: return "Multiple Choice"
        case .explain:   return "Explanation"
        case .blank:     return "Fill in the Blank"
        case .html:      return "HTML Code"
        }
    }
}

private enum DraftQuestionSelection: Hashable {
    case builtIn(DraftQuestionType)
    case custom(String)
}

// MARK: - Draft Question

private struct DraftQuestion: Identifiable {
    let id = UUID()

    /// Keeps multiple choice option order identical between the quiz PDF and the answer key PDF.
    let shuffleSeed = UInt64.random(in: UInt64.min...UInt64.max)

    var prompt: String = ""
    var type: DraftQuestionType = .typed
    var customFormatID: String? = nil
    var positionPairs: [QuestionPlacement] = []

    // .typed
    var typedAnswer: String = ""

    // .twoChoice
    var correctAnswer: String = ""
    var wrongAnswers: String = ""

    // .explain
    var explanationAnswer: String = ""

    // .blank
    var blankStart: String = ""
    var blankAnswer: String = ""
    var blankEnd: String = ""

    // .html
    var htmlReference: String = ""

    // Optional fields
    var media: QuestionMedia? = nil
    var group: String = ""
}

// MARK: - PDF Export

private enum PDFExportMode {
    case quiz
    case answerKey
    case both

    var fileSuffix: String {
        switch self {
        case .quiz:      return "Quiz"
        case .answerKey: return "Answer Key"
        case .both:      return "Quiz + Answer Key"
            
        }
    }
}

private struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

private struct ActivityView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

private struct SeededRNG: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

private enum QuizPDFExporter {

    private static let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")

    private static func t(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Multiple choice options in a stable, per-question order.
    private static func options(for q: DraftQuestion) -> (options: [String], correctIndex: Int) {
        let correct = t(q.correctAnswer)
        let wrongs = q.wrongAnswers
            .split(separator: ",")
            .map { t(String($0)) }
            .filter { !$0.isEmpty }

        var rng = SeededRNG(state: q.shuffleSeed)
        let shuffled = ([correct] + wrongs).shuffled(using: &rng)
        let idx = shuffled.firstIndex(of: correct) ?? 0
        return (shuffled, idx)
    }

    private static func customFormat(for question: DraftQuestion,
                                     in formats: [CustomQuestionFormat]) -> CustomQuestionFormat? {
        guard let id = question.customFormatID else { return nil }
        return formats.first { $0.id == id }
    }

    static func makePDF(
        title: String,
        questions: [DraftQuestion],
        formats: [CustomQuestionFormat],
        mode: PDFExportMode,
        fileName: String
    ) -> URL? {

        let titleAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 24)]
        let headAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 14)]
        let bodyAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 13)]
        let monoAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        ]

        var sections: [NSAttributedString] = []

        // MARK: Quiz section

        if mode == .quiz || mode == .both {

            let text = NSMutableAttributedString()
            func add(_ s: String, _ attrs: [NSAttributedString.Key: Any]) {
                text.append(NSAttributedString(string: s, attributes: attrs))
            }

            add("\(title)\n\n", titleAttrs)
            add("Name: ______________________    Date: ______________\n\n", bodyAttrs)

            for (i, q) in questions.enumerated() {
                let n = i + 1

                if let format = customFormat(for: q, in: formats) {
                    switch format.responseMode {
                    case .typed:
                        add("\(n). \(t(q.prompt))\n", headAttrs)
                        add("Answer: ______________________________\n\n", bodyAttrs)
                    case .choices:
                        add("\(n). \(t(q.prompt))\n", headAttrs)
                        for (j, opt) in options(for: q).options.enumerated() {
                            add("      \(letters[j % 26])) \(opt)\n", bodyAttrs)
                        }
                        add("\n", bodyAttrs)
                    case .positioning:
                        add("\(n). \(t(q.prompt))\n", headAttrs)
                        for placement in q.positionPairs {
                            add("      \(t(placement.item)): ____________________\n", bodyAttrs)
                        }
                        add("\n", bodyAttrs)
                    }
                    continue
                }

                switch q.type {

                case .typed:
                    add("\(n). \(t(q.prompt))\n", headAttrs)
                    add("Answer: ______________________________\n\n", bodyAttrs)

                case .twoChoice:
                    add("\(n). \(t(q.prompt))\n", headAttrs)
                    for (j, opt) in options(for: q).options.enumerated() {
                        add("      \(letters[j % 26])) \(opt)\n", bodyAttrs)
                    }
                    add("\n", bodyAttrs)

                case .blank:
                    add("\(n). \(t(q.blankStart)) ______________ \(t(q.blankEnd))\n\n", headAttrs)

                case .explain:
                    add("\(n). \(t(q.prompt))\n", headAttrs)
                    add("Answer:\n\n\n\n\n\n", bodyAttrs)

                case .html:
                    add("\(n). \(t(q.prompt))\n", headAttrs)
                    add("Write your code below:\n\n\n\n\n\n\n\n\n", bodyAttrs)
                }
            }

            sections.append(text)
        }

        // MARK: Answer key section

        if mode == .answerKey || mode == .both {

            let text = NSMutableAttributedString()
            func add(_ s: String, _ attrs: [NSAttributedString.Key: Any]) {
                text.append(NSAttributedString(string: s, attributes: attrs))
            }

            add("\(title) - Answer Key\n\n", titleAttrs)

            for (i, q) in questions.enumerated() {
                let n = i + 1

                if let format = customFormat(for: q, in: formats) {
                    switch format.responseMode {
                    case .typed:
                        add("\(n). \(t(q.typedAnswer))\n\n", bodyAttrs)
                    case .choices:
                        let o = options(for: q)
                        add("\(n). \(letters[o.correctIndex % 26]) (\(t(q.correctAnswer)))\n\n", bodyAttrs)
                    case .positioning:
                        let positionNames = Dictionary(uniqueKeysWithValues: format.targetPositions.map { ($0.id, $0.name) })
                        let answers = q.positionPairs.map { "\(t($0.item)) → \(positionNames[$0.target] ?? $0.target)" }
                        add("\(n). \(answers.joined(separator: ", "))\n\n", bodyAttrs)
                    }
                    continue
                }

                switch q.type {

                case .typed:
                    add("\(n). \(t(q.typedAnswer))\n\n", bodyAttrs)

                case .twoChoice:
                    let o = options(for: q)
                    add("\(n). \(letters[o.correctIndex % 26]) (\(t(q.correctAnswer)))\n\n", bodyAttrs)

                case .blank:
                    add("\(n). \(t(q.blankAnswer))\n\n", bodyAttrs)

                case .explain:
                    add("\(n). \(t(q.explanationAnswer))\n\n", bodyAttrs)

                case .html:
                    add("\(n).\n", bodyAttrs)
                    add("\(t(q.htmlReference))\n\n", monoAttrs)
                }
            }

            sections.append(text)
        }

        // MARK: Render (each section starts on a new page)

        let pageRect = CGRect(x: 0, y: 0, width: 612, height: 792)
        let margin: CGFloat = 54
        let textRect = pageRect.insetBy(dx: margin, dy: margin)
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)

        let data = renderer.pdfData { ctx in
            for section in sections {

                let framesetter = CTFramesetterCreateWithAttributedString(section)
                var location = 0

                while location < section.length {
                    ctx.beginPage()

                    let cg = ctx.cgContext
                    cg.saveGState()
                    cg.translateBy(x: 0, y: pageRect.height)
                    cg.scaleBy(x: 1, y: -1)
                    cg.textMatrix = .identity

                    let path = CGPath(rect: textRect, transform: nil)
                    let frame = CTFramesetterCreateFrame(
                        framesetter,
                        CFRange(location: location, length: 0),
                        path,
                        nil
                    )
                    CTFrameDraw(frame, cg)
                    let visible = CTFrameGetVisibleStringRange(frame)
                    cg.restoreGState()

                    if visible.length == 0 { break }
                    location += visible.length
                }
            }
        }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(fileName).pdf")

        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}


// MARK: - Glass prominent helper

private struct GlassProminentIfAvailable: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.buttonStyle(.glassProminent)
        } else {
            content
        }
    }
}

extension View {
    func glassProminentIfAvailable() -> some View {
        modifier(GlassProminentIfAvailable())
    }
}

// MARK: - QuizMakerView

struct QuizMakerView: View {
    @Environment(\.classicUIEnabled) private var isClassicUIEnabled

    /// Optional callback fired after a quiz is successfully saved.
    var onSave: (() -> Void)? = nil

    /// Passed in from ContentView (it owns the Plus / membership logic).
    var libraryBackgroundActive: Bool = false

    @State private var scannedText: String

    init(onSave: (() -> Void)? = nil,
         scannedText: String = "",
         libraryBackgroundActive: Bool = false) {
        self.onSave = onSave
        self.libraryBackgroundActive = libraryBackgroundActive
        _scannedText = State(initialValue: scannedText)
    }

    @AppStorage("explanationunsup")
    private var explanationunsup: Bool = false

    @AppStorage("AB_toolbarassist") private var toolbarassist: Bool = false

    @AppStorage("libraryMode")
    private var libraryModeRaw: String = LibraryMode.projects.rawValue

    private var libraryMode: LibraryMode {
        LibraryMode(rawValue: libraryModeRaw) ?? .projects
    }

    private var teacherMode: Bool {
        libraryMode == .teacher
    }

    private var explanationAvailable: Bool {
        explanationunsup || ShoquizAI.isAvailable
    }

    @AppStorage("AB_quizLibraryBackground") private var quizLibraryBackground: Bool = false

    @AppStorage("shoquiz.customQuestionFormats.v1") private var customQuestionFormatsJSON = "[]"
    @AppStorage("shoquiz.myQuizIndexCodeWord") private var myQuizIndexCodeWord = ""
    @State private var showCustomQuestionFormats = false
    @State private var editingQuestionFormat: CustomQuestionFormat? = nil

    @State private var quizTitle: String = ""
    @State private var reuseAnswersAsWrong: Bool = false
    @State private var draftQuestions: [DraftQuestion] = []

    @State private var showSavedAlert = false
    @State private var savedFileName = ""

    @State private var showSaveError = false
    @State private var saveErrorMessage = ""

    // Load-file state
    @State private var showImporter = false
    @State private var pendingImportURL: URL? = nil
    @State private var showOverwriteConfirm = false
    @State private var showLoadError = false
    @State private var loadErrorMessage = ""

    // Audio / video attach state
    @State private var mediaTargetID: UUID? = nil

    // PDF + AI
    @State private var shareItem: ShareItem? = nil
    @State private var showAI = false

    // B64 export
    @State private var showCopiedAlert = false
    @State private var copiedMessage = ""

    // MARK: - File Types

    /// `.item` accepts every file, so the picker never greys out .shoquizn files
    /// (custom extensions aren't usable types unless declared in Info.plist).
    /// loadFile() validates by decoding anyway.
    private var quizFileTypes: [UTType] {
        [.item]
    }

    private var customQuestionFormats: [CustomQuestionFormat] {
        guard let data = customQuestionFormatsJSON.data(using: .utf8),
              let formats = try? JSONDecoder().decode([CustomQuestionFormat].self, from: data) else {
            return []
        }
        return formats
    }

    private var customQuestionFormatsBinding: Binding<[CustomQuestionFormat]> {
        Binding(
            get: { customQuestionFormats },
            set: { saveCustomQuestionFormats($0) }
        )
    }

    private func saveCustomQuestionFormats(_ formats: [CustomQuestionFormat]) {
        guard let data = try? JSONEncoder().encode(formats),
              let json = String(data: data, encoding: .utf8) else { return }
        customQuestionFormatsJSON = json
    }

    private func saveCustomQuestionFormat(_ format: CustomQuestionFormat) {
        var formats = customQuestionFormats
        if let index = formats.firstIndex(where: { $0.id == format.id }) {
            formats[index] = format
        } else {
            formats.append(format)
        }
        saveCustomQuestionFormats(formats)
        editingQuestionFormat = nil
    }

    private func presentCustomQuestionFormats() {
        showCustomQuestionFormats = true
    }

    // MARK: - Save directory

    /// Where new quizzes are written: the user-picked folder on Mac,
    /// the app's Documents everywhere else.
    private var saveDirectory: URL {
#if targetEnvironment(macCatalyst)
        MacSaveFolder.url
#else
        ShoquizViewModel.docs
#endif
    }

    private var savedAlertMessage: String {
#if targetEnvironment(macCatalyst)
        let place = MacSaveFolder.isCustom ? "your chosen folder" : "the Shoquiz folder"
        return "Saved as \(savedFileName) in \(place). It's also in Recent on the Home tab."
#else
        return "Saved as \(savedFileName). You'll find it in your Library."
#endif
    }

    // MARK: - Body

    var body: some View {
        withSheetsAndToolbar
            .alert("Quiz Saved", isPresented: $showSavedAlert) {
                Button("OK") { resetForm() }
            } message: {
                Text(savedAlertMessage)
            }
            .alert("Couldn't Save Quiz", isPresented: $showSaveError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(saveErrorMessage)
            }
            .alert("Couldn't Load File", isPresented: $showLoadError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(loadErrorMessage)
            }
            .confirmationDialog(
                "Replace Current Quiz?",
                isPresented: $showOverwriteConfirm,
                titleVisibility: .visible
            ) {
                Button("Load File", role: .destructive) {
                    if let url = pendingImportURL { loadFile(from: url) }
                    pendingImportURL = nil
                }
                Button("Cancel", role: .cancel) { pendingImportURL = nil }
            } message: {
                Text("Loading a file will replace the title and questions you're currently editing.")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(backgroundLayer)
    }

    private var withSheetsAndToolbar: some View {
        formBase
            .sheet(isPresented: $showAI) { aiSheet }
            .sheet(isPresented: $showCustomQuestionFormats) {
                CustomQuestionFormatLibraryView(formats: customQuestionFormatsBinding)
            }
            .sheet(item: $editingQuestionFormat) { format in
                CustomQuestionFormatEditorView(
                    format: format,
                    onSave: saveCustomQuestionFormat,
                    onCancel: { editingQuestionFormat = nil }
                )
            }
            .sheet(item: $shareItem) { item in
                ActivityView(url: item.url)
            }
            .toolbar { toolbarContent }
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: quizFileTypes,
                allowsMultipleSelection: false
            ) { result in
                handleFileImport(result)
            }
    }

    private var formBase: some View {
        Form {
            scannedSection
            quizInfoSection
            questionsSection
            countSection
            Section {
                Color.clear.frame(height: 50)
            }
            .listRowBackground(Color.clear)
        }
        .navigationTitle("Quiz Maker")
        .overlay(alignment: .bottomTrailing) { floatingAIButton }
    }

    @ViewBuilder
    private var backgroundLayer: some View {
        if libraryBackgroundActive && quizLibraryBackground {
            LibraryBackgroundView().ignoresSafeArea()
        }
    }

    @ViewBuilder
    private var aiSheet: some View {
        if #available(iOS 16.0, *) {
            AIAssistantView(scannedText: scannedText, isTeacherMode: libraryMode == .teacher, onAdd: addSuggestions)
        }
    }

    @ViewBuilder
    private var floatingAIButton: some View {
        if #available(iOS 16.0, *), ShoquizAI.isAvailable, !toolbarassist {
            Button {
                showAI = true
            } label: {
                Image(systemName: "sparkles")
                    .font(.title2.weight(.semibold))
                    .foregroundColor(.white)
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(Color.accentColor))
                    .shoquizGlassEffect(.interactive, in: Circle(), fallback: Color.clear)
            }
            .padding(20)
        }
    }

    @ViewBuilder
    private var scannedSection: some View {
        if !scannedText.isEmpty {
            Section(
                header: Text("Scanned Text"),
                footer: Text("This is the raw text pulled from your worksheet. Copy the parts you need into the questions below.")
            ) {
                TextEditor(text: $scannedText)
                    .font(.system(.footnote, design: .monospaced))
                    .frame(minHeight: 160)
            }
        }
    }

    private var quizInfoSection: some View {
        Section(
            header: Text("Quiz Info"),
            footer: Text("Multiple choice questions use other questions' correct answers as their wrong answers, so you don't have to type any.")
        ) {
            TextField("Quiz Title", text: $quizTitle)
            Toggle("Use Other Answers as Wrong Answers", isOn: $reuseAnswersAsWrong)
        }
    }

    private var customQuestionFormatsSection: some View {
        Section(
            header: Text("Question Formats"),
            footer: Text("Create reusable formats here, then choose one from More while editing a question. Shared quizzes include the formats they use.")
        ) {
            Button {
                presentCustomQuestionFormats()
            } label: {
                HStack {
                    Label("Manage formats", systemImage: "slider.horizontal.3")
                    Spacer()
                    Text("\(customQuestionFormats.count)")
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var questionsSection: some View {
        Section(
            header: Text("Questions"),
            footer: Text("Tap a question to edit it. Swipe left to delete.")
        ) {
            if draftQuestions.isEmpty {
                Text("No questions yet. Tap \"Add Question\" below to start.")
                    .foregroundColor(.secondary)
                    .font(.callout)
            }

            ForEach($draftQuestions) { question in
                DisclosureGroup {
                    questionEditor(for: question)
                } label: {
                    questionLabel(for: question.wrappedValue)
                }
            }
            .onDelete { offsets in
                draftQuestions.remove(atOffsets: offsets)
            }

            Button(action: addQuestion) {
                Label("Add Question", systemImage: "plus.circle.fill")
            }
            .classicButtonTone(.success)
        }
    }

    @ViewBuilder
    private var countSection: some View {
        if !draftQuestions.isEmpty {
            Section {
                HStack {
                    Text("Questions")
                    Spacer()
                    Text(String(draftQuestions.count))
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    // MARK: - Toolbar
    // No `if` directly inside ToolbarContentBuilder (needs iOS 16+).
    // Conditions live inside the group's normal ViewBuilder instead.

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .navigationBarLeading) {
            Button(isClassicUIEnabled ? "Load" : "Load File") {
                mediaTargetID = nil
                showImporter = true
            }
            .accessibilityLabel("Load File")
            .classicButtonTone(.secondary, compact: true)
        }

        ToolbarItemGroup(placement: .navigationBarTrailing) {
            trailingToolbarButtons
        }
    }



    @ViewBuilder
    private var trailingToolbarButtons: some View {
        if #available(iOS 16.0, *), ShoquizAI.isAvailable, toolbarassist {
            Button { showAI = true } label: {
                Image(systemName: "sparkles")
            }
            .glassProminentIfAvailable()
        }
            Menu {
                Section("Share") {
                    Button("Quiz File (.shoquizn)") { exportQuizFile() }
                }
                Section("Export") {
                    Button("Quiz (PDF)") { exportPDF(.quiz) }
                    if teacherMode {
                        Button("Answer Key (PDF)") { exportPDF(.answerKey) }
                        Button("Quiz + Answer Key (PDF)") { exportPDF(.both) }
                    }
                }
            } label: {
                Image(systemName: "square.and.arrow.up")
            }
            .disabled(!canSaveQuiz())
        

        Button("Save") { saveQuiz() }
            .classicButtonTone(.success)
            .glassProminentIfAvailable()
            .disabled(!canSaveQuiz())
    }
    // MARK: - File Import Handling

    private func handleFileImport(_ result: Result<[URL], Error>) {

        // The same picker is used for attaching audio/video to a question.
        if mediaTargetID != nil {
            handleMediaImport(result)
            return
        }

        switch result {

        case .success(let urls):

            guard let url = urls.first else { return }

            let hasExistingTitle = !quizTitle
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .isEmpty

            if hasExistingTitle || !draftQuestions.isEmpty {
                pendingImportURL = url
                showOverwriteConfirm = true
            } else {
                loadFile(from: url)
            }

        case .failure(let error):
            loadErrorMessage = "Could not open file: \(error.localizedDescription)"
            showLoadError = true
        }
    }

    // MARK: - Media Import Handling

    private func handleMediaImport(_ result: Result<[URL], Error>) {
        guard let id = mediaTargetID,
              let index = draftQuestions.firstIndex(where: { $0.id == id }) else { return }
        mediaTargetID = nil

        switch result {

        case .success(let urls):

            guard let url = urls.first else { return }

            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }

            do {
                let ext = url.pathExtension.lowercased()

                guard let kind = QuestionMedia.kind(forExtension: ext) else {
                    loadErrorMessage = "That file isn't a supported audio or video format."
                    showLoadError = true
                    return
                }

                let raw = try Data(contentsOf: url)

                guard raw.count <= QuestionMedia.maxBytes else {
                    loadErrorMessage = "That file is too large. Keep clips under 10 MB."
                    showLoadError = true
                    return
                }

                draftQuestions[index].media = QuestionMedia(
                    kind: kind,
                    ext: ext,
                    data: raw.base64EncodedString()
                )

            } catch {
                loadErrorMessage = "Couldn't read that file: \(error.localizedDescription)"
                showLoadError = true
            }

        case .failure(let error):
            if (error as? CocoaError)?.code == .userCancelled { return }
            loadErrorMessage = "Could not open file: \(error.localizedDescription)"
            showLoadError = true
        }
    }

    // MARK: - Row Label

    @ViewBuilder
    private func questionLabel(for question: DraftQuestion) -> some View {

        let typeLabel = customFormat(for: question.customFormatID)?.name ?? question.type.label

        VStack(alignment: .leading, spacing: 4) {

            if question.type == .blank {

                if question.blankStart.isEmpty && question.blankEnd.isEmpty {
                    Text("New Question")
                } else {
                    Text("\(question.blankStart) ____ \(question.blankEnd)")
                        .lineLimit(2)
                }

            } else if question.prompt.isEmpty {

                Text("New Question")

            } else {

                Text(question.prompt)
                    .lineLimit(2)
            }

            HStack(spacing: 6) {
                Text(typeLabel)
                if !question.group.isEmpty {
                    Text("· \(question.group)")
                }

                if let media = question.media {
                    Image(systemName: media.isVideo ? "video.fill" : "waveform")
                }
            }
            .font(.caption)
            .foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
    }

    // MARK: - Question Editor (split into small pieces for the type-checker)

    @ViewBuilder
    private func questionEditor(for question: Binding<DraftQuestion>) -> some View {
        Group {
            promptField(for: question)
            typePicker(for: question)
            groupField(for: question)
            typeFields(for: question)
            mediaFields(for: question)
        }
    }

    private var existingGroups: [String] {
        var seen = Set<String>()
        return draftQuestions
            .map { trimmed($0.group) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    @ViewBuilder
    private func groupField(for question: Binding<DraftQuestion>) -> some View {
        HStack {
            TextField("Group (optional)", text: question.group)
            if !existingGroups.isEmpty {
                Menu {
                    Button("No Group") { question.wrappedValue.group = "" }
                    ForEach(existingGroups, id: \.self) { g in
                        Button(g) { question.wrappedValue.group = g }
                    }
                } label: {
                    Image(systemName: "folder")
                }
            }
        }
    }
    
    @ViewBuilder
    private func promptField(for question: Binding<DraftQuestion>) -> some View {
        if question.wrappedValue.type != .blank {
            TextField("Question prompt", text: question.prompt)
                .padding(.top, 4)
        }
    }

    private func typePicker(for question: Binding<DraftQuestion>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Question type")
                .font(.subheadline.weight(.medium))

            HStack(spacing: 8) {
                Picker("Question type", selection: primaryTypeSelection(for: question)) {
                    Text("Typed").tag(DraftQuestionType?.some(.typed))
                    Text("Choices").tag(DraftQuestionType?.some(.twoChoice))
                    Text("Blank").tag(DraftQuestionType?.some(.blank))
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: .infinity)

                Menu {
                    if explanationAvailable || ShoquizAI.isAvailable {
                        Section("More built-in types") {
                            if explanationAvailable {
                                Button {
                                    applyTypeSelection(.builtIn(.explain), to: question)
                                } label: {
                                    typeMenuLabel(DraftQuestionType.explain.label,
                                                  isSelected: question.wrappedValue.customFormatID == nil
                                                    && question.wrappedValue.type == .explain)
                                }
                            }

                            if ShoquizAI.isAvailable {
                                Button {
                                    applyTypeSelection(.builtIn(.html), to: question)
                                } label: {
                                    typeMenuLabel(DraftQuestionType.html.label,
                                                  isSelected: question.wrappedValue.customFormatID == nil
                                                    && question.wrappedValue.type == .html)
                                }
                            }
                        }
                    }

                    if !customQuestionFormats.isEmpty {
                        Section("Custom formats") {
                            ForEach(customQuestionFormats) { format in
                                Button {
                                    applyTypeSelection(.custom(format.id), to: question)
                                } label: {
                                    typeMenuLabel(format.name,
                                                  isSelected: question.wrappedValue.customFormatID == format.id)
                                }
                            }
                        }
                    }

                    Button {
                        presentCustomQuestionFormats()
                    } label: {
                        Label("Create or edit formats", systemImage: "slider.horizontal.3")
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text("More")
                        if question.wrappedValue.customFormatID != nil
                            || question.wrappedValue.type == .explain
                            || question.wrappedValue.type == .html {
                            Image(systemName: "checkmark")
                                .font(.caption.weight(.semibold))
                        }
                    }
                    .frame(minWidth: 46)
                }
                .buttonStyle(.bordered)
                .glassProminentIfAvailable()
                .accessibilityLabel("More question types and custom formats")
            }
        }
    }

    private func primaryTypeSelection(for question: Binding<DraftQuestion>) -> Binding<DraftQuestionType?> {
        Binding(
            get: {
                if let format = customFormat(for: question.wrappedValue.customFormatID) {
                    switch format.responseMode {
                    case .typed: return .some(.typed)
                    case .choices: return .some(.twoChoice)
                    case .positioning: return nil
                    }
                }

                switch question.wrappedValue.type {
                case .typed, .twoChoice, .blank:
                    return .some(question.wrappedValue.type)
                case .explain, .html:
                    return nil
                }
            },
            set: { type in
                guard let type else { return }
                applyTypeSelection(.builtIn(type), to: question)
            }
        )
    }

    private func applyTypeSelection(_ selection: DraftQuestionSelection,
                                    to question: Binding<DraftQuestion>) {
        switch selection {
        case .builtIn(let type):
            question.wrappedValue.customFormatID = nil
            question.wrappedValue.type = type

        case .custom(let id):
            if question.wrappedValue.customFormatID != id {
                question.wrappedValue.positionPairs = []
            }
            question.wrappedValue.customFormatID = id

            switch customFormat(for: id)?.responseMode {
            case .typed:
                question.wrappedValue.type = .typed
            case .choices:
                question.wrappedValue.type = .twoChoice
            case .positioning, nil:
                question.wrappedValue.type = .typed
            }
        }
    }

    @ViewBuilder
    private func typeMenuLabel(_ title: String, isSelected: Bool) -> some View {
        if isSelected {
            Label(title, systemImage: "checkmark")
        } else {
            Text(title)
        }
    }

    @ViewBuilder
    private func typeFields(for question: Binding<DraftQuestion>) -> some View {
        if let format = customFormat(for: question.wrappedValue.customFormatID) {
            customQuestionFields(for: question, format: format)
        } else if question.wrappedValue.customFormatID != nil {
            VStack(alignment: .leading, spacing: 8) {
                Text("This custom format isn't available in the local format library.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Create or edit formats") { presentCustomQuestionFormats() }
            }
        } else {
            switch question.wrappedValue.type {
            case .typed:
                typedFields(for: question)
            case .twoChoice:
                choiceFields(for: question)
            case .blank:
                blankFields(for: question)
            case .html:
                htmlFields(for: question)
            case .explain:
                explainFields(for: question)
            }
        }
    }

    @ViewBuilder
    private func customQuestionFields(for question: Binding<DraftQuestion>,
                                      format: CustomQuestionFormat) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: format.responseMode == .typed ? "character.textbox" :
                      format.responseMode == .choices ? "list.bullet" : "mappin.and.ellipse")
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 3) {
                    Text(format.name)
                        .font(.headline)
                    Text(customFormatSummary(format))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 4)

                Button("Edit format") { editingQuestionFormat = format }
                    .font(.caption)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.secondary.opacity(0.08))
            )

            VStack(alignment: .leading, spacing: 8) {
                Text("Question inputs")
                    .font(.subheadline.weight(.semibold))

                switch format.responseMode {
                case .typed:
                    TextField("Correct answer", text: question.typedAnswer)
                        .accessibilityLabel("Correct answer for \(format.name)")
                        .accessibilityHint("Enter the accepted answer for this question.")
                    Text(format.matchingRule.title + (format.caseSensitive ? " · Case sensitive" : ""))
                        .font(.caption2)
                        .foregroundStyle(.secondary)

                case .choices:
                    choiceFields(for: question)

                case .positioning:
                    positionFields(for: question, format: format)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.secondary.opacity(0.05))
            )
        }
    }

    @ViewBuilder
    private func positionFields(for question: Binding<DraftQuestion>,
                                format: CustomQuestionFormat) -> some View {
        ForEach(question.positionPairs) { $placement in
            VStack(alignment: .leading, spacing: 8) {
                TextField("Item to move", text: $placement.item)
                Picker("Correct position", selection: $placement.target) {
                    ForEach(format.targetPositions) { position in
                        Text(position.name).tag(position.id)
                    }
                }
                .pickerStyle(.menu)
                HStack {
                    Spacer()
                    Button(role: .destructive) {
                        question.wrappedValue.positionPairs.removeAll { $0.id == placement.id }
                    } label: {
                        Label("Remove item", systemImage: "trash")
                    }
                    .font(.caption)
                }
            }
            .padding(.vertical, 4)
        }

        Button {
            let firstPosition = format.targetPositions.first?.id ?? ""
            question.wrappedValue.positionPairs.append(QuestionPlacement(item: "", target: firstPosition))
        } label: {
            Label("Add movable item", systemImage: "plus")
        }

        Text("Add the movable items for this question and assign each one to a target position.")
            .font(.caption2)
            .foregroundStyle(.secondary)
    }

    private func customFormatSummary(_ format: CustomQuestionFormat) -> String {
        switch format.responseMode {
        case .typed:
            let caseNote = format.caseSensitive ? " · Case-sensitive" : ""
            return "Typed answer · \(format.matchingRule.title)\(caseNote)"
        case .choices:
            return "Multiple choice"
        case .positioning:
            return "Place items · \(format.targetPositions.count) positions"
        }
    }

    private func typedFields(for question: Binding<DraftQuestion>) -> some View {
        TextField("Correct answer", text: question.typedAnswer)
    }

    @ViewBuilder
    private func choiceFields(for question: Binding<DraftQuestion>) -> some View {
        TextField("Correct answer", text: question.correctAnswer)

        if reuseAnswersAsWrong {
            Text("Wrong answers will come from your other multiple choice questions.")
                .font(.caption2)
                .foregroundColor(.secondary)
        } else {
            TextField("Wrong answers (comma separated)", text: question.wrongAnswers)

            Text("Example: 1703, 1720, 1700")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
    }

    @ViewBuilder
    private func blankFields(for question: Binding<DraftQuestion>) -> some View {
        TextField("Text before the blank", text: question.blankStart)

        TextField("Correct answer for the blank", text: question.blankAnswer)

        TextField("Text after the blank (optional)", text: question.blankEnd)

        Text("Example: \"Benjamin Franklin is not\" ▁▁▁▁ \".\" with the answer \"a turkey\"")
            .font(.caption2)
            .foregroundColor(.secondary)
    }

    @ViewBuilder
    private func htmlFields(for question: Binding<DraftQuestion>) -> some View {
        TextEditor(text: question.htmlReference)
            .font(.system(.body, design: .monospaced))
            .frame(minHeight: 120)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.secondary.opacity(0.3))
            )

        Text("Enter reference HTML, CSS, or JavaScript. Functionally equivalent code in a different style can still earn credit.")
            .font(.caption2)
            .foregroundColor(.secondary)
    }

    @ViewBuilder
    private func explainFields(for question: Binding<DraftQuestion>) -> some View {
        TextEditor(text: question.explanationAnswer)
            .frame(minHeight: 120)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.secondary.opacity(0.3))
            )

        Text("Enter the ideal answer. Answers with different wording can still be marked correct when they mean the same thing.")
            .font(.caption2)
            .foregroundColor(.secondary)
    }

    @ViewBuilder
    private func mediaFields(for question: Binding<DraftQuestion>) -> some View {
        if let media = question.wrappedValue.media {
            QuestionMediaView(media: media)

            HStack {
                Text("\(media.kind.capitalized) · \(ByteCountFormatter.string(fromByteCount: Int64(media.byteCount), countStyle: .file))")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Spacer()

                Button("Remove", role: .destructive) {
                    question.wrappedValue.media = nil
                }
                .buttonStyle(.borderless)
            }
        }

        Button {
            mediaTargetID = question.wrappedValue.id
            showImporter = true
        } label: {
            Label(
                question.wrappedValue.media == nil ? "Add Audio or Video" : "Replace Audio or Video",
                systemImage: "paperclip"
            )
        }
        .buttonStyle(.borderless)
    }

    // MARK: - Actions

    private func addQuestion() {
        draftQuestions.append(DraftQuestion())
    }

    private func resetForm() {
        quizTitle = ""
        reuseAnswersAsWrong = false
        draftQuestions = []
    }

    /// Turns AI suggestions into real draft questions.
    private func addSuggestions(_ items: [AIQuestionSuggestion]) {
        for s in items {
            var d = DraftQuestion()

            switch s.type {

            case "2choice":
                d.type = .twoChoice
                d.prompt = s.prompt
                d.correctAnswer = s.answer
                d.wrongAnswers = s.wrongAnswers

            case "blank":
                d.type = .blank
                d.blankStart = s.blankStart.isEmpty ? s.prompt : s.blankStart
                d.blankAnswer = s.answer
                d.blankEnd = s.blankEnd

            default:
                d.type = .typed
                d.prompt = s.prompt
                d.typedAnswer = s.answer
            }

            draftQuestions.append(d)
        }
    }

    private func exportPDF(_ mode: PDFExportMode) {

        let title = quizTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = sanitizedFileName(title.isEmpty ? "Untitled Quiz" : title)

        // The PDF exporter reads wrongAnswers directly, so fill them in first.
        let pdfQuestions = draftQuestions.map { d -> DraftQuestion in
            var c = d
            if reuseAnswersAsWrong && isChoiceQuestion(c) {
                c.wrongAnswers = reusedWrongAnswers(for: d)
            }
            return c
        }

        if let url = QuizPDFExporter.makePDF(
            title: title.isEmpty ? "Untitled Quiz" : title,
            questions: pdfQuestions,
            formats: customQuestionFormats,
            mode: mode,
            fileName: "\(base) - \(mode.fileSuffix)"
        ) {
            shareItem = ShareItem(url: url)
        } else {
            saveErrorMessage = "Could not create the PDF."
            showSaveError = true
        }
    }

    // MARK: - Validation

    private func trimmed(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func canSaveQuiz() -> Bool {

        if trimmed(quizTitle).isEmpty { return false }
        if draftQuestions.isEmpty { return false }

        for q in draftQuestions {

            if let format = customFormat(for: q.customFormatID) {
                guard !trimmed(q.prompt).isEmpty else { return false }
                switch format.responseMode {
                case .typed:
                    if trimmed(q.typedAnswer).isEmpty { return false }
                case .choices:
                    if trimmed(q.correctAnswer).isEmpty { return false }
                    if reuseAnswersAsWrong {
                        if reusedWrongAnswers(for: q).isEmpty { return false }
                    } else if trimmed(q.wrongAnswers).isEmpty {
                        return false
                    }
                case .positioning:
                    let items = q.positionPairs.map { trimmed($0.item) }
                    let targetIDs = Set(format.targetPositions.map(\.id))
                    guard !items.isEmpty,
                          items.allSatisfy({ !$0.isEmpty }),
                          Set(items.map { $0.lowercased() }).count == items.count,
                          q.positionPairs.allSatisfy({ targetIDs.contains($0.target) })
                    else { return false }
                }
                continue
            }

            if q.customFormatID != nil { return false }

            if q.type == .blank {
                if trimmed(q.blankStart).isEmpty { return false }
                if trimmed(q.blankAnswer).isEmpty { return false }
                continue
            }

            if trimmed(q.prompt).isEmpty { return false }

            switch q.type {
            case .typed:
                if trimmed(q.typedAnswer).isEmpty { return false }
            case .twoChoice:
                if trimmed(q.correctAnswer).isEmpty { return false }
                if reuseAnswersAsWrong {
                    if reusedWrongAnswers(for: q).isEmpty { return false }
                } else if trimmed(q.wrongAnswers).isEmpty {
                    return false
                }
            case .html:
                if trimmed(q.htmlReference).isEmpty { return false }
            case .explain:
                if trimmed(q.explanationAnswer).isEmpty { return false }
            case .blank:
                break
            }
        }

        return true
    }

    // MARK: - Export helpers

    /// Picks up to 3 correct answers from the other multiple choice questions.
    /// Skips duplicates, the question's own answer, and answers containing commas
    /// (the player splits options on commas).
    private func reusedWrongAnswers(for draft: DraftQuestion) -> String {
        let correct = trimmed(draft.correctAnswer)
        var seen = Set<String>([correct.lowercased()])
        var pool: [String] = []

        for q in draftQuestions where isChoiceQuestion(q) && q.id != draft.id {
            let a = trimmed(q.correctAnswer)
            if a.isEmpty || a.contains(",") { continue }
            if seen.insert(a.lowercased()).inserted { pool.append(a) }
        }

        var rng = SeededRNG(state: draft.shuffleSeed)
        return pool.shuffled(using: &rng).prefix(3).joined(separator: ", ")
    }

    private func isChoiceQuestion(_ draft: DraftQuestion) -> Bool {
        if let format = customFormat(for: draft.customFormatID) {
            return format.responseMode == .choices
        }
        return draft.type == .twoChoice
    }

    private func customFormat(for id: String?) -> CustomQuestionFormat? {
        guard let id else { return nil }
        return customQuestionFormats.first { $0.id == id }
    }

    private func promptText(for draft: DraftQuestion) -> String {
        let source: String
        if draft.type == .blank {
            source = "\(trimmed(draft.blankStart)) ____ \(trimmed(draft.blankEnd))"
                .trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            source = trimmed(draft.prompt)
        }
        return source.isEmpty ? "Question" : source
    }

    /// Every export path (save, .shoquizn, HTML) goes through this wrapper,
    /// so the media attachment is included everywhere.
    private func exportQuestion(from draft: DraftQuestion) -> ExportQuestion {
        var q = baseExportQuestion(from: draft)
        q.media = draft.media
        let g = trimmed(draft.group)
        q.group = g.isEmpty ? nil : g
        q.order = draftQuestions.firstIndex(where: { $0.id == draft.id })
        return q
    }

    private func baseExportQuestion(from draft: DraftQuestion) -> ExportQuestion {
        let prompt = promptText(for: draft)

        if let format = customFormat(for: draft.customFormatID) {
            switch format.responseMode {
            case .typed:
                return ExportQuestion(type: ["typed", "custom"], prompts: [prompt],
                                      answers: [trimmed(draft.typedAnswer)],
                                      customFormatID: format.id)
            case .choices:
                let wrongs = reuseAnswersAsWrong
                    ? reusedWrongAnswers(for: draft)
                    : trimmed(draft.wrongAnswers)
                return ExportQuestion(type: ["2choice", "custom"], prompts: [prompt],
                                      checkanswers: [trimmed(draft.correctAnswer)],
                                      wronganswers: [wrongs],
                                      customFormatID: format.id)
            case .positioning:
                let placements = draft.positionPairs.map {
                    QuestionPlacement(id: $0.id,
                                      item: trimmed($0.item),
                                      target: trimmed($0.target))
                }
                return ExportQuestion(type: ["position", "custom"], prompts: [prompt],
                                      customFormatID: format.id,
                                      customPlacements: placements)
            }
        }

        switch draft.type {
        case .typed:
            return ExportQuestion(type: ["typed"], prompts: [prompt],
                                  answers: [trimmed(draft.typedAnswer)])
        case .twoChoice:
            let wrongs = reuseAnswersAsWrong
                ? reusedWrongAnswers(for: draft)
                : trimmed(draft.wrongAnswers)
            return ExportQuestion(type: ["2choice"], prompts: [prompt],
                                  checkanswers: [trimmed(draft.correctAnswer)],
                                  wronganswers: [wrongs])
        case .blank:
            return ExportQuestion(type: ["blank"], prompts: [], answers: [],
                                  checkanswers: [], wronganswers: [],
                                  start: [trimmed(draft.blankStart)],
                                  blank: [trimmed(draft.blankAnswer)],
                                  end: [trimmed(draft.blankEnd)])
        case .html:
            return ExportQuestion(type: ["html"], prompts: [prompt],
                                  refrence: [trimmed(draft.htmlReference)])
        case .explain:
            return ExportQuestion(type: ["explain"], prompts: [prompt],
                                  answers: [trimmed(draft.explanationAnswer)])
        }
    }

    private func buildExportData() -> ExportQuizData {
        var dict: [String: ExportQuestion] = [:]

        for draft in draftQuestions {
            let prompt = promptText(for: draft)
            var key = prompt
            var suffix = 2
            while dict[key] != nil {
                key = "\(prompt) (\(suffix))"
                suffix += 1
            }
            dict[key] = exportQuestion(from: draft)
        }

        let formatIDs = Set(draftQuestions.compactMap(\.customFormatID))
        let usedFormats = customQuestionFormats.filter { formatIDs.contains($0.id) }
        let indexWord = myQuizIndexCodeWord.trimmingCharacters(in: .whitespacesAndNewlines)

        return ExportQuizData(title: trimmed(quizTitle),
                              questions: dict,
                              reuseanswers: reuseAnswersAsWrong ? true : nil,
                              customQuestionFormats: usedFormats.isEmpty ? nil : usedFormats,
                              questionFormatIndex: usedFormats.isEmpty || indexWord.isEmpty ? nil : indexWord,
                              questionFormatIndexURL: usedFormats.isEmpty || indexWord.isEmpty
                                ? nil
                                : OnlineQuizConfig.sharedIndexesURL.appendingPathComponent(indexWord).absoluteString)
    }

    private func encodedQuizFile() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        return try encoder.encode(buildExportData())
    }

    // MARK: - Save

    private func saveQuiz() {
        if !canSaveQuiz() { return }

        do {
            let jsonData = try encodedQuizFile()
            let fileName = uniqueFileName(for: trimmed(quizTitle))
            let fileURL = saveDirectory.appendingPathComponent(fileName)

            try jsonData.write(to: fileURL, options: .atomic)

#if targetEnvironment(macCatalyst)
            // The Mac home pane lists Recents, so the new quiz shows up there.
            MacRecentQuizzes.shared.add(fileURL)
#endif

            savedFileName = fileName
            showSavedAlert = true
            onSave?()

        } catch {
            saveErrorMessage = "Could not save quiz: \(error.localizedDescription)"
            showSaveError = true
        }
    }

    // MARK: - Sharing (.shoquizn / HTML)

    private var displayTitle: String {
        let t = trimmed(quizTitle)
        return t.isEmpty ? "Untitled Quiz" : t
    }

    private func quizHTML() -> String? {
        let payload = HTMLQuizData(
            title: displayTitle,
            questions: draftQuestions.map(exportQuestion(from:))
        )

        guard
            let data = try? JSONEncoder().encode(payload),
            var json = String(data: data, encoding: .utf8)
        else { return nil }

        // "<" only appears inside JSON strings, so this is safe and stops "</script>" breaking the page.
        json = json.replacingOccurrences(of: "<", with: "\\u003c")

        return QuizHTMLBuilder.html(title: displayTitle, quizJSON: json)
    }

    private func exportQuizFile() {
        do {
            let data = try encodedQuizFile()
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("\(sanitizedFileName(displayTitle)).shoquizn")
            try data.write(to: url, options: .atomic)
            shareItem = ShareItem(url: url)
        } catch {
            saveErrorMessage = "Could not create the quiz file: \(error.localizedDescription)"
            showSaveError = true
        }
    }

    private func exportHTMLFile() {
        guard let html = quizHTML() else {
            saveErrorMessage = "Could not create the HTML quiz."
            showSaveError = true
            return
        }

        do {
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("\(sanitizedFileName(displayTitle)).html")
            try html.write(to: url, atomically: true, encoding: .utf8)
            shareItem = ShareItem(url: url)
        } catch {
            saveErrorMessage = "Could not save the HTML quiz: \(error.localizedDescription)"
            showSaveError = true
        }
    }

    private func copyHTMLLink() {
        guard let html = quizHTML(), let data = html.data(using: .utf8) else {
            saveErrorMessage = "Could not create the HTML quiz."
            showSaveError = true
            return
        }

        let link = "data:text/html;base64," + data.base64EncodedString()
        UIPasteboard.general.string = link

        if link.count > 2_000_000 {
            copiedMessage = "Copied, but this link is very long (\(link.count) characters) and many browsers won't open it. Share the HTML file instead."
        } else {
            copiedMessage = "Paste it into your browser's address bar to play the quiz."
        }
        showCopiedAlert = true
    }

    // MARK: - Load

    private func loadFile(from url: URL) {

        let accessed = url.startAccessingSecurityScopedResource()

        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }

        do {
            let fileData = try Data(contentsOf: url)

            let decoded = try JSONDecoder().decode(
                ImportQuizData.self,
                from: fileData
            )

            let fallbackTitle = url.deletingPathExtension().lastPathComponent

            let decodedTitle = decoded.title?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            quizTitle = decodedTitle.isEmpty ? fallbackTitle : decodedTitle
            reuseAnswersAsWrong = decoded.reuseanswers ?? false

            if let importedFormats = decoded.customQuestionFormats, !importedFormats.isEmpty {
                var mergedFormats = customQuestionFormats
                for importedFormat in importedFormats {
                    if let index = mergedFormats.firstIndex(where: { $0.id == importedFormat.id }) {
                        mergedFormats[index] = importedFormat
                    } else {
                        mergedFormats.append(importedFormat)
                    }
                }
                saveCustomQuestionFormats(mergedFormats)
            }

            let sortedEntries = decoded.questions.sorted {
                let a = $0.value.order ?? Int.max
                let b = $1.value.order ?? Int.max
                return a == b ? $0.key < $1.key : a < b
            }

            var loadedQuestions: [DraftQuestion] = []

            for entry in sortedEntries {

                let key = entry.key
                let question = entry.value

                var draft = DraftQuestion()

                draft.prompt = question.prompts.first ?? key
                draft.media = question.media
                draft.group = question.group ?? ""

                if let formatID = question.customFormatID {
                    draft.customFormatID = formatID
                    draft.positionPairs = question.customPlacements ?? []

                    switch customFormat(for: formatID)?.responseMode {
                    case .typed:
                        draft.type = .typed
                        draft.typedAnswer = question.answers?.first ?? ""
                    case .choices:
                        draft.type = .twoChoice
                        draft.correctAnswer = question.checkanswers?.first ?? ""
                        draft.wrongAnswers = question.wronganswers?.first ?? ""
                    case .positioning:
                        draft.type = .twoChoice
                    case nil:
                        draft.type = question.type.contains("2choice") ? .twoChoice : .typed
                        draft.typedAnswer = question.answers?.first ?? ""
                        draft.correctAnswer = question.checkanswers?.first ?? ""
                        draft.wrongAnswers = question.wronganswers?.first ?? ""
                    }

                } else if question.type.contains("blank") {

                    draft.type = .blank
                    draft.blankStart = question.start?.first ?? ""
                    draft.blankAnswer = question.blank?.first ?? ""
                    draft.blankEnd = question.end?.first ?? ""

                } else if question.type.contains("html") {

                    draft.type = .html
                    draft.htmlReference = question.refrence?.first ?? ""

                } else if question.type.contains("explain") {

                    draft.type = .explain
                    draft.explanationAnswer = question.answers?.first ?? ""

                } else if question.type.contains("typed") {

                    draft.type = .typed
                    draft.typedAnswer = question.answers?.first ?? ""

                } else {

                    draft.type = .twoChoice
                    draft.correctAnswer = question.checkanswers?.first ?? ""
                    draft.wrongAnswers = question.wronganswers?.first ?? ""
                }

                loadedQuestions.append(draft)
            }

            draftQuestions = loadedQuestions

        } catch {
            loadErrorMessage = "That file doesn't look like a valid quiz: \(error.localizedDescription)"
            showLoadError = true
        }
    }

    // MARK: - File Naming Helpers

    private func uniqueFileName(for title: String) -> String {

        let base = sanitizedFileName(title.isEmpty ? "Untitled Quiz" : title)

        let docsURL = saveDirectory

        var candidate = "\(base).shoquizn"
        var attempt = 2

        while FileManager.default.fileExists(
            atPath: docsURL.appendingPathComponent(candidate).path
        ) {
            candidate = "\(base) \(attempt).shoquizn"
            attempt += 1
        }

        return candidate
    }

    private func sanitizedFileName(_ name: String) -> String {

        let invalidCharacters = CharacterSet(charactersIn: "/\\:?%*|\"<>")

        return name
            .components(separatedBy: invalidCharacters)
            .joined(separator: "-")
    }
}
