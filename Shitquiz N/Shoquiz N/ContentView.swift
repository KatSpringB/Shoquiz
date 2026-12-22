//
//  ContentView.swift
//  Shoquiz N
//

import SwiftUI
import Combine

#if os(macOS)
import AppKit
import UniformTypeIdentifiers
#endif

// MARK: - Data Models
struct ShoquizData: Codable {
    var questions: [String: Question]
}

struct Question: Codable {
    var type: [String] // ["typed"] or ["2choice"]
    var prompts: [String]
    var answers: [String]?         // For typed questions
    var checkanswers: [String]?    // For 2choice
    var wronganswers: [String]?    // For 2choice
}

// MARK: - Sheet Mode Enum
enum SheetMode: Identifiable {
    case study
    case quiz
    case settings

    var id: Int { hashValue }
}

// MARK: - Settings Model
class Settings: ObservableObject {
    @Published var touchBarEnabled: Bool = false
    @Published var selectedAppIcon: String = "AppIcon" {
        didSet { updateAppIcon() }
    }

    private static let settingsFileName = "Nsettings.json"

    private struct CodableSettings: Codable {
        var touchBarEnabled: Bool
        var selectedAppIcon: String
    }

    init() {
        load()
    }

    func updateAppIcon() {
#if os(macOS)
        if selectedAppIcon == "AppIcon" {
            if let icon = NSImage(named: "AppIcon") {
                NSApplication.shared.applicationIconImage = icon
            }
        } else if selectedAppIcon == "TBAppIcon" {
            if let iconURL = Bundle.main.url(forResource: "TBAppIcon", withExtension: "icns"),
               let iconImage = NSImage(contentsOf: iconURL) {
                NSApplication.shared.applicationIconImage = iconImage
            }
        }
#endif
    }

    private static var settingsURL: URL {
        let folder = URL(fileURLWithPath: "/Library/Application Support/ShoquizStudent")
        return folder.appendingPathComponent(settingsFileName)
    }

    func save() {
        let folder = URL(fileURLWithPath: "/Library/Application Support/ShoquizStudent")
        let url = Self.settingsURL
        let fm = FileManager.default
        if !fm.fileExists(atPath: folder.path) {
            try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        let codable = CodableSettings(touchBarEnabled: touchBarEnabled, selectedAppIcon: selectedAppIcon)
        do {
            let data = try JSONEncoder().encode(codable)
            try data.write(to: url)
        } catch {
            print("Failed to save settings: \(error)")
        }
    }

    func load() {
        let url = Self.settingsURL
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode(CodableSettings.self, from: data)
            self.touchBarEnabled = decoded.touchBarEnabled
            self.selectedAppIcon = decoded.selectedAppIcon
            updateAppIcon()
        } catch {
            print("Failed to load settings: \(error)")
        }
    }
}

// MARK: - ViewModel
class ShoquizViewModel: ObservableObject {
    @Published var shoquizFiles: [URL] = []
    @Published var selectedFile: URL?
    @Published var data: ShoquizData?

    @Published var activeSheet: SheetMode? = nil
    @Published var quizResults: [QuizResult] = []
    @Published var shuffledQuestions: [(String, Question)] = []

    struct QuizResult: Identifiable {
        let id = UUID()
        let question: String
        let userAnswer: String
        let correctAnswers: [String]
        let isCorrect: Bool
    }

    init() {
        loadShoquizFiles()
    }

    func loadShoquizFiles() {
        let fm = FileManager.default

        let studentFolder = URL(fileURLWithPath: "/Library/Application Support/ShoquizStudent")
        let teacherFolder = URL(fileURLWithPath: "/Library/Application Support/Shoquiz")

        var found: [URL] = []

        // Load student files
        if let files = try? fm.contentsOfDirectory(at: studentFolder, includingPropertiesForKeys: nil) {
            found += files.filter {
                $0.pathExtension == "shoquizstudent" ||
                $0.pathExtension == "shoquizstudentn"
            }
        }

        // Load teacher files
        if let files = try? fm.contentsOfDirectory(at: teacherFolder, includingPropertiesForKeys: nil) {
            found += files.filter {
                $0.pathExtension == "shoquiz" ||
                $0.pathExtension == "shoquizn"
            }
        }

        shoquizFiles = found
    }

    func loadSelectedFile() {
        guard let url = selectedFile else { return }
        do {
            let jsonData = try Data(contentsOf: url)
            data = try JSONDecoder().decode(ShoquizData.self, from: jsonData)
        } catch {
            print("Failed to load Shoquiz: \(error)")
        }
    }

    func resetQuiz() {
        quizResults.removeAll()
        shuffledQuestions = []
    }

    func shuffleQuestions() {
        guard let questions = data?.questions else {
            shuffledQuestions = []
            return
        }
        shuffledQuestions = questions.sorted(by: { $0.key < $1.key })
    }

    func checkAnswer(for question: String, userAnswer: String) {
        guard let details = data?.questions[question] else { return }

        var correctAnswers: [String] = []
        var isCorrect = false

        if details.type.contains("typed"), let answers = details.answers {
            correctAnswers = answers
            isCorrect = answers.contains { $0.lowercased() == userAnswer.lowercased() }
        } else if details.type.contains("2choice"), let answers = details.checkanswers {
            correctAnswers = answers
            isCorrect = answers.contains { $0.lowercased() == userAnswer.lowercased() }
        }

        let result = QuizResult(question: question, userAnswer: userAnswer, correctAnswers: correctAnswers, isCorrect: isCorrect)
        quizResults.append(result)
    }
}

// MARK: - macOS Import Function
#if os(macOS)
extension ShoquizViewModel {
    func importStudentQuizFiles() {
        let panel = NSOpenPanel()
        panel.message = "Choose Student Quiz Data:"
        panel.prompt = "Choose"
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first

        panel.begin { response in
            guard response == .OK else { return }
            let selected = panel.urls
            let fm = FileManager.default
            let destination = URL(fileURLWithPath: "/Library/Application Support/ShoquizStudent")

            if !fm.fileExists(atPath: destination.path) {
                try? fm.createDirectory(at: destination, withIntermediateDirectories: true)
            }

            for url in selected {
                let dest = destination.appendingPathComponent(url.lastPathComponent)
                if fm.fileExists(atPath: dest.path) {
                    try? fm.removeItem(at: dest)
                }
                try? fm.moveItem(at: url, to: dest)
            }

            DispatchQueue.main.async {
                self.loadShoquizFiles()
            }
        }
    }
}
#endif

// MARK: - ContentView
struct ContentView: View {
    @StateObject var viewModel = ShoquizViewModel()
    @StateObject var settings = Settings()

    var body: some View {
        VStack(spacing: 20) {
            Text("Sh*tquiz Launcher")
                .font(.largeTitle)
                .bold()

            if viewModel.shoquizFiles.isEmpty {
                Text("No Shoquiz files found in this folder.")
                    .foregroundColor(.red)
            } else {
                Picker("Select a Shoquiz file", selection: $viewModel.selectedFile) {
                    ForEach(viewModel.shoquizFiles, id: \.self) { file in
                        Text(file.lastPathComponent).tag(file as URL?)
                    }
                }
                .labelsHidden()
                .frame(width: 300)
            }

            HStack(spacing: 20) {
                Button("Study Mode") {
                    viewModel.loadSelectedFile()
                    viewModel.activeSheet = .study
                }
                .disabled(viewModel.selectedFile == nil)

                Button("Quiz Mode") {
                    viewModel.loadSelectedFile()
                    viewModel.resetQuiz()
                    viewModel.shuffleQuestions()
                    viewModel.activeSheet = .quiz
                }
                .disabled(viewModel.selectedFile == nil)

                Button("Settings") {
                    viewModel.activeSheet = .settings
                }

                Button("Install Quiz Data") {
                    viewModel.importStudentQuizFiles()
                }
            }
        }
        .padding()
        .frame(width: 500, height: 340)
        .background(
            AngularGradient(
                gradient: Gradient(colors: [
                    Color(hex: "44D7B6"),
                    Color(hex: "4479D7"),
                    Color(hex: "F0E6FF")
                ]),
                center: .center
            )
            .blur(radius: 10)
            .opacity(0.8)
        )
        .cornerRadius(20)
        .shadow(radius: 10)
        .sheet(item: $viewModel.activeSheet) { sheet in
            switch sheet {
            case .study:
                if let data = viewModel.data {
                    StudyView(data: data)
                } else {
                    Text("Data not loaded").frame(width: 300, height: 200)
                }
            case .quiz:
                QuizView(viewModel: viewModel, touchBarEnabled: settings.touchBarEnabled)
            case .settings:
                SettingsView(settings: settings)
            }
        }
        .onAppear {
            settings.updateAppIcon()
        }
    }
}

// MARK: - StudyView
struct StudyView: View {
    let data: ShoquizData
    @Environment(\.presentationMode) var presentationMode

    var body: some View {
        VStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    Text("Study Mode")
                        .font(.title)
                        .bold()

                    ForEach(data.questions.keys.sorted(), id: \.self) { key in
                        if let question = data.questions[key] {
                            VStack(alignment: .leading) {
                                Text(key)
                                    .font(.headline)
                                if question.type.contains("typed"), let answers = question.answers {
                                    Text(answers.joined(separator: ", "))
                                        .foregroundColor(.secondary)
                                } else if question.type.contains("2choice"), let answers = question.checkanswers {
                                    Text(answers.joined(separator: ", "))
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                    }
                }
                .padding()
            }

            Button("Close") {
                presentationMode.wrappedValue.dismiss()
            }
            .padding(.top)
        }
        .frame(width: 500, height: 400)
    }
}

// MARK: - SettingsView
struct SettingsView: View {
    @ObservedObject var settings: Settings
    @Environment(\.presentationMode) var presentationMode

    var body: some View {
        VStack(spacing: 20) {
            Toggle("Enable Touch Bar", isOn: $settings.touchBarEnabled)
                .frame(width: 250)

            Picker("App Icon", selection: $settings.selectedAppIcon) {
                Text("Default").tag("AppIcon")
            }
            .pickerStyle(.radioGroup)
            .frame(width: 250)

            Button("Save & Close") {
                settings.save()
                presentationMode.wrappedValue.dismiss()
            }
        }
        .padding()
        .frame(width: 300, height: 200)
    }
}

// MARK: - QuizView
struct QuizView: View {
    @ObservedObject var viewModel: ShoquizViewModel
    var touchBarEnabled: Bool

    @State private var currentQuestionIndex = 0
    @State private var userAnswer = ""
    @State private var shuffledColors: [Color] = []

    @Environment(\.presentationMode) var presentationMode

    let kahootColors: [Color] = [
        Color(hex: "FF4245"), Color(hex: "FF9230"), Color(hex: "FFD600"),
        Color(hex: "30D158"), Color(hex: "00DAC3"), Color(hex: "00D2E0"),
        Color(hex: "3CD3FE"), Color(hex: "0091FF"), Color(hex: "6D7CFF"),
        Color(hex: "DB34F2")
    ]

    var questions: [(String, Question)] { viewModel.shuffledQuestions }

    var body: some View {
        VStack(spacing: 20) {
            if currentQuestionIndex < questions.count {
                let (key, question) = questions[currentQuestionIndex]

                Text("Question \(currentQuestionIndex + 1)/\(questions.count)")
                    .font(.headline)

                Text(question.prompts.randomElement() ?? "")
                    .font(.title2)

                if question.type.contains("typed") {
                    TextField("Your answer", text: $userAnswer)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                        .frame(width: 300)
                } else if question.type.contains("2choice") {
                    let correctOptions = question.checkanswers?.flatMap { $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } } ?? []
                    let wrongOptions = question.wronganswers?.flatMap { $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } } ?? []
                    let allOptions = correctOptions + wrongOptions

                    if touchBarEnabled {
                        VStack(spacing: 8) {
                            Text("Use the Touch Bar to choose an answer.")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                                .frame(width: 380)
                            if !userAnswer.isEmpty {
                                Text("Selected: \(userAnswer)")
                                    .bold()
                                    .padding(.top, 4)
                            } else {
                                Text("No answer selected")
                                    .foregroundColor(.secondary)
                            }
                        }
                        .frame(width: 380)
                    } else {
                        VStack(spacing: 12) {
                            if shuffledColors.count == allOptions.count {
                                ForEach(Array(allOptions.enumerated()), id: \.offset) { index, option in
                                    let color = shuffledColors[index]
                                    Button(action: { userAnswer = option }) {
                                        Text(option)
                                            .foregroundColor(.white)
                                            .frame(maxWidth: .infinity)
                                            .padding()
                                            .background(userAnswer == option ? color.opacity(0.7) : color)
                                            .cornerRadius(10)
                                    }
                                }
                            }
                        }
                        .frame(width: 350)
                        .onAppear {
                            if shuffledColors.count != allOptions.count {
                                shuffledColors = kahootColors.shuffled().prefix(allOptions.count).map { $0 }
                            }
                        }
                    }
                }

                Button("Submit") { submitCurrent() }
                    .padding(.top)
                    .disabled(userAnswer.isEmpty)

            } else {
                Text("Quiz Results")
                    .font(.title)
                    .bold()

                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(viewModel.quizResults) { result in
                            VStack(alignment: .leading) {
                                Text(result.question).bold()
                                Text("Your answer: \(result.userAnswer)")
                                    .foregroundColor(result.isCorrect ? .green : .red)
                                if !result.isCorrect {
                                    Text("Correct: \(result.correctAnswers.joined(separator: ", "))")
                                        .foregroundColor(.blue)
                                }
                            }
                            Divider()
                        }
                    }
                    .padding()
                }

                Button("Close") { presentationMode.wrappedValue.dismiss() }
                    .padding(.top)
            }
        }
        .padding()
        .frame(width: 500, height: 450)
        #if os(macOS)
        .background(
            TouchBarHostView(
                currentQuestionIndex: $currentQuestionIndex,
                userAnswer: $userAnswer,
                questions: questions,
                touchBarEnabled: touchBarEnabled,
                onSubmit: { submitCurrent() }
            )
            .frame(width: 0, height: 0)
        )
        #endif
    }

    private func submitCurrent() {
        guard currentQuestionIndex < questions.count else { return }
        let (key, _) = questions[currentQuestionIndex]
        guard !userAnswer.isEmpty else { return }
        viewModel.checkAnswer(for: key, userAnswer: userAnswer)
        userAnswer = ""
        currentQuestionIndex += 1
        shuffledColors = []
    }
}

#if os(macOS)
// MARK: - TouchBar
fileprivate struct TouchBarHostView: NSViewControllerRepresentable {
    @Binding var currentQuestionIndex: Int
    @Binding var userAnswer: String
    var questions: [(String, Question)]
    var touchBarEnabled: Bool
    var onSubmit: () -> Void

    func makeNSViewController(context: Context) -> TouchBarHostingController {
        let vc = TouchBarHostingController()
        vc.onSelect = { selection in DispatchQueue.main.async { self.userAnswer = selection } }
        vc.onSubmit = { DispatchQueue.main.async { self.onSubmit() } }
        return vc
    }

    func updateNSViewController(_ nsViewController: TouchBarHostingController, context: Context) {
        if currentQuestionIndex < questions.count {
            let (_, question) = questions[currentQuestionIndex]
            if touchBarEnabled && question.type.contains("2choice") {
                let correctOptions = question.checkanswers?.flatMap { $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } } ?? []
                let wrongOptions = question.wronganswers?.flatMap { $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } } ?? []
                nsViewController.updateOptions(correctOptions + wrongOptions)
            } else { nsViewController.updateOptions([]) }
        } else { nsViewController.updateOptions([]) }
    }
}

fileprivate class TouchBarHostingController: NSViewController, NSTouchBarDelegate {
    private var options: [String] = []
    var onSelect: ((String) -> Void)?
    var onSubmit: (() -> Void)?

    private func optionIdentifier(index: Int) -> NSTouchBarItem.Identifier { NSTouchBarItem.Identifier("com.shoquiz.option.\(index)") }
    private var submitIdentifier: NSTouchBarItem.Identifier { NSTouchBarItem.Identifier("com.shoquiz.submit") }

    override func viewDidAppear() {
        super.viewDidAppear()
        self.view.window?.makeFirstResponder(self)
        self.touchBar = makeTouchBar()
        self.view.window?.touchBar = self.touchBar
    }

    override var acceptsFirstResponder: Bool { true }

    func updateOptions(_ newOptions: [String]) {
        if newOptions != options {
            options = newOptions
            DispatchQueue.main.async {
                self.touchBar = self.makeTouchBar()
                self.view.window?.touchBar = self.touchBar
            }
        }
    }

    override func makeTouchBar() -> NSTouchBar? {
        guard !options.isEmpty else { return nil }
        let tb = NSTouchBar()
        tb.delegate = self
        tb.defaultItemIdentifiers = options.indices.map { optionIdentifier(index: $0) } + [submitIdentifier]
        return tb
    }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        if identifier == submitIdentifier {
            let item = NSCustomTouchBarItem(identifier: identifier)
            let btn = NSButton(title: "Submit", target: self, action: #selector(submitTapped(_:)))
            btn.bezelColor = NSColor.systemBlue
            item.view = btn
            return item
        }

        if identifier.rawValue.hasPrefix("com.shoquiz.option.") {
            guard let idxString = identifier.rawValue.split(separator: ".").last,
                  let idx = Int(idxString), idx < options.count else { return nil }
            let title = options[idx]
            let item = NSCustomTouchBarItem(identifier: identifier)
            let btn = NSButton(title: title, target: self, action: #selector(optionTapped(_:)))
            btn.tag = idx
            btn.setButtonType(.momentaryPushIn)
            item.view = btn
            return item
        }

        return nil
    }

    @objc private func optionTapped(_ sender: NSButton) {
        guard sender.tag >= 0 && sender.tag < options.count else { return }
        onSelect?(options[sender.tag])
    }

    @objc private func submitTapped(_ sender: NSButton) { onSubmit?() }
}
#endif

// MARK: - Color Hex Extension
extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 6: (a, r, g, b) = (255, (int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        case 8: (a, r, g, b) = ((int >> 24) & 0xFF, (int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default: (a, r, g, b) = (255,0,0,0)
        }
        self.init(.sRGB, red: Double(r)/255, green: Double(g)/255, blue: Double(b)/255, opacity: Double(a)/255)
    }
}

// MARK: - App Entry
@main
struct ShoquizApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
