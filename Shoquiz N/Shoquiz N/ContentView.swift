//
//  ContentView.swift
//  Shoquiz N
//

import SwiftUI
import Combine
#if os(macOS)
import AppKit
#endif

// MARK: - Data Models
struct ShoquizData: Codable {
    var questions: [String: Question]
}

struct Question: Codable {
    var type: [String] // ["typed"], ["2choice"], ["truefalse"], ["algebra"], ["math"]
    var prompts: [String]
    
    // typed
    var answers: [String]?
    
    // 2choice
    var checkanswers: [String]?
    var wronganswers: [String]?
    
    // true/false
    var correctBool: Bool?
    
    // algebra + math
    var expression: String?
    var result: String?
    
    func allOptions() -> [String] {
        if type.contains("typed"), let a = answers { return a }
        if type.contains("2choice") { return ((checkanswers ?? []) + (wronganswers ?? [])).shuffled() }
        if type.contains("truefalse") { return ["True","False"] }
        return []
    }
}

// MARK: - Sheet Mode Enum
enum SheetMode: Identifiable {
    case study, quiz, settings
    var id: Int { hashValue }
}

// MARK: - Settings Model
class Settings: ObservableObject {
    @Published var touchBarEnabled: Bool = false
    @Published var selectedAppIcon: String = "AppIcon" { didSet { updateAppIcon() } }
    private static let settingsFileName = "Nsettings.json"

    private struct CodableSettings: Codable {
        var touchBarEnabled: Bool
        var selectedAppIcon: String
    }

    init() { load() }

    func updateAppIcon() {
#if os(macOS)
        if selectedAppIcon == "AppIcon" {
            if let icon = NSImage(named: "AppIcon") { NSApplication.shared.applicationIconImage = icon }
        } else if selectedAppIcon == "TBAppIcon" {
            if let url = Bundle.main.url(forResource: "TBAppIcon", withExtension: "icns"),
               let img = NSImage(contentsOf: url) {
                NSApplication.shared.applicationIconImage = img
            }
        }
#endif
    }

    private static var settingsURL: URL {
        let folder = URL(fileURLWithPath: "/Library/Application Support/Shoquiz")
        return folder.appendingPathComponent(settingsFileName)
    }

    func save() {
        let folder = URL(fileURLWithPath: "/Library/Application Support/Shoquiz")
        let fm = FileManager.default
        if !fm.fileExists(atPath: folder.path) {
            try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        let codable = CodableSettings(touchBarEnabled: touchBarEnabled, selectedAppIcon: selectedAppIcon)
        if let data = try? JSONEncoder().encode(codable) {
            try? data.write(to: Self.settingsURL)
        }
    }

    func load() {
        let url = Self.settingsURL
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(CodableSettings.self, from: data) {
            touchBarEnabled = decoded.touchBarEnabled
            selectedAppIcon = decoded.selectedAppIcon
            updateAppIcon()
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

    init() { loadShoquizFiles() }

    func loadShoquizFiles() {
        let folder = URL(fileURLWithPath: "/Library/Application Support/Shoquiz")
        if let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) {
            shoquizFiles = files.filter { $0.pathExtension == "shoquiz" || $0.pathExtension == "shoquizn" }
        }
    }

    func loadSelectedFile() {
        guard let url = selectedFile else { return }
        if let data = try? Data(contentsOf: url) {
            self.data = try? JSONDecoder().decode(ShoquizData.self, from: data)
        }
    }

    func resetQuiz() { quizResults.removeAll(); shuffledQuestions.removeAll() }

    func shuffleQuestions() {
        guard let q = data?.questions else { return }
        shuffledQuestions = q.sorted(by: { $0.key < $1.key })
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
        } else if details.type.contains("truefalse"), let correct = details.correctBool {
            correctAnswers = [correct ? "True":"False"]
            isCorrect = userAnswer.lowercased() == (correct ? "true":"false")
        } else if (details.type.contains("algebra") || details.type.contains("math")),
                  let result = details.result {
            correctAnswers = [result]
            isCorrect = userAnswer.trimmingCharacters(in: .whitespaces) == result
        }

        quizResults.append(QuizResult(question: question, userAnswer: userAnswer, correctAnswers: correctAnswers, isCorrect: isCorrect))
    }
}

// MARK: - ContentView
struct ContentView: View {
    @StateObject var viewModel = ShoquizViewModel()
    @StateObject var settings = Settings()

    var body: some View {
        VStack(spacing: 20) {
            Text("Shoquiz Launcher")
                .font(.largeTitle)
                .bold()

            if viewModel.shoquizFiles.isEmpty {
                Text("No Shoquiz files found.")
                    .foregroundColor(.red)
            } else {
                Picker("Select a Shoquiz file", selection: $viewModel.selectedFile) {
                    ForEach(viewModel.shoquizFiles, id: \.self) {
                        Text($0.lastPathComponent).tag($0 as URL?)
                    }
                }
                .labelsHidden()
                .frame(width: 300)
            }

            HStack(spacing: 20) {
                Button("Study Mode") {
                    viewModel.loadSelectedFile()
                    viewModel.activeSheet = .study
                }.disabled(viewModel.selectedFile == nil)

                Button("Quiz Mode") {
                    viewModel.loadSelectedFile()
                    viewModel.resetQuiz()
                    viewModel.shuffleQuestions()
                    viewModel.activeSheet = .quiz
                }.disabled(viewModel.selectedFile == nil)

                Button("Settings") { viewModel.activeSheet = .settings }
            }
        }
        .padding()
        .frame(width: 500, height: 340)
        .background(
            AngularGradient(
                gradient: Gradient(colors: [Color(hex: "94789C"), Color(hex: "44D7B6"), Color(hex: "FFF8E6")]),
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
                if let data = viewModel.data { StudyView(data: data) }
            case .quiz:
                QuizView(viewModel: viewModel, touchBarEnabled: settings.touchBarEnabled)
            case .settings:
                SettingsView(settings: settings)
            }
        }
        .onAppear { settings.updateAppIcon() }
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
                    Text("Study Mode").font(.title).bold()
                    ForEach(data.questions.keys.sorted(), id: \.self) { key in
                        if let question = data.questions[key] {
                            VStack(alignment: .leading) {
                                Text(key).font(.headline)
                                if question.type.contains("typed"), let answers = question.answers {
                                    Text(answers.joined(separator: ", ")).foregroundColor(.secondary)
                                } else if question.type.contains("2choice"), let answers = question.checkanswers {
                                    Text(answers.joined(separator: ", ")).foregroundColor(.secondary)
                                } else if question.type.contains("truefalse"), let correct = question.correctBool {
                                    Text(correct ? "True" : "False").foregroundColor(.secondary)
                                } else if question.type.contains("algebra") || question.type.contains("math") {
                                    Text(question.expression ?? "").foregroundColor(.secondary)
                                    Text(question.result ?? "").foregroundColor(.secondary)
                                }
                            }
                        }
                    }
                }.padding()
            }

            Button("Close") { presentationMode.wrappedValue.dismiss() }
                .padding(.top)
        }
        .frame(width: 500, height: 400)
    }
}

// MARK: - QuizView
struct QuizView: View {
    @ObservedObject var viewModel: ShoquizViewModel
    var touchBarEnabled: Bool

    @State private var currentQuestionIndex = 0
    @State private var userAnswer = ""
    @State private var shuffledColors: [Color] = []
    @State private var shownPrompt: String = ""

    @Environment(\.presentationMode) var presentationMode

    let kahootColors: [Color] = [
        Color(hex:"FF4245"), Color(hex:"FF9230"), Color(hex:"FFD600"),
        Color(hex:"30D158"), Color(hex:"00DAC3"), Color(hex:"00D2E0"),
        Color(hex:"3CD3FE"), Color(hex:"0091FF"), Color(hex:"6D7CFF"), Color(hex:"DB34F2")
    ]

    var questions: [(String, Question)] { viewModel.shuffledQuestions }

    @State private var touchBarController: TouchBarHostView?

    var body: some View {
        VStack(spacing: 20) {
            if currentQuestionIndex < questions.count {
                let (_, q) = questions[currentQuestionIndex]

                Text("Question \(currentQuestionIndex+1)/\(questions.count)")
                    .font(.headline)

                Text(shownPrompt).font(.title2)

                if q.type.contains("typed") || q.type.contains("algebra") || q.type.contains("math") {
                    if let expr = q.expression { Text(expr).font(.title3) }
                    TextField("Answer", text: $userAnswer)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                        .frame(width: 300)
                } else if q.type.contains("truefalse") {
                    HStack(spacing:20) {
                        Button("True") { userAnswer = "True" }
                        Button("False") { userAnswer = "False" }
                    }
                } else if q.type.contains("2choice") {
                    VStack(spacing:12) {
                        // Split each element by commas and trim whitespace
                        let correctOptions = (q.checkanswers ?? []).flatMap { $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } }
                        let wrongOptions = (q.wronganswers ?? []).flatMap { $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } }
                        let allOptions = correctOptions + wrongOptions

                        ForEach(Array(allOptions.enumerated()), id:\.offset) { index, option in
                            let color = shuffledColors.count > index ? shuffledColors[index] : kahootColors[index % kahootColors.count]
                            Button(action:{ userAnswer = option }) {
                                Text(option)
                                    .foregroundColor(.white)
                                    .frame(maxWidth:.infinity)
                                    .padding()
                                    .background(userAnswer==option ? color.opacity(0.7) : color)
                                    .cornerRadius(10)
                            }
                        }
                    }
                    .frame(width:350)
                    .onAppear {
                        if shuffledColors.count != ((q.checkanswers ?? []) + (q.wronganswers ?? [])).count {
                            shuffledColors = kahootColors.shuffled().prefix(((q.checkanswers ?? []) + (q.wronganswers ?? [])).count).map{$0}
                        }
                    }
                }

                Button("Submit") { submitCurrent() }
                    .padding(.top)
                    .disabled(userAnswer.isEmpty)

            } else {
                ScrollView {
                    VStack(alignment:.leading, spacing:10) {
                        Text("Quiz Results").font(.title).bold()
                        ForEach(viewModel.quizResults) { r in
                            VStack(alignment:.leading) {
                                Text(r.question).bold()
                                Text("Your answer: \(r.userAnswer)").foregroundColor(r.isCorrect ? .green : .red)
                                if !r.isCorrect { Text("Correct: \(r.correctAnswers.joined(separator: ", "))").foregroundColor(.blue) }
                            }
                            Divider()
                        }
                    }.padding()
                }

                Button("Close") { presentationMode.wrappedValue.dismiss() }.padding(.top)
            }
        }
        .padding()
        .frame(width:500, height:450)
#if os(macOS)
        .background(
            TouchBarHostView(currentQuestionIndex:$currentQuestionIndex,
                             userAnswer:$userAnswer,
                             questions:questions,
                             touchBarEnabled:touchBarEnabled,
                             onSubmit:{ submitCurrent() })
            .frame(width:0,height:0)
        )
#endif
        .onAppear { loadPrompt() }
        .onChange(of: currentQuestionIndex) { _ in loadPrompt() }
    }

    private func loadPrompt() {
        guard currentQuestionIndex < questions.count else { return }
        shownPrompt = questions[currentQuestionIndex].1.prompts.randomElement() ?? ""
    }

    private func submitCurrent() {
        guard currentQuestionIndex < questions.count else { return }
        let key = questions[currentQuestionIndex].0
        viewModel.checkAnswer(for:key, userAnswer:userAnswer)
        userAnswer = ""
        currentQuestionIndex += 1
        shuffledColors = []
    }
}
#if os(macOS)
// MARK: - TouchBar
fileprivate struct TouchBarHostView: NSViewControllerRepresentable {
    @Binding var currentQuestionIndex:Int
    @Binding var userAnswer:String
    var questions:[(String,Question)]
    var touchBarEnabled:Bool
    var onSubmit:()->Void

    func makeNSViewController(context: Context) -> TouchBarHostingController {
        let vc = TouchBarHostingController()
        vc.onSelect = { selection in DispatchQueue.main.async { self.userAnswer = selection } }
        vc.onSubmit = { DispatchQueue.main.async { self.onSubmit() } }
        return vc
    }

    func updateNSViewController(_ nsViewController: TouchBarHostingController, context: Context) {
        guard currentQuestionIndex < questions.count else { nsViewController.updateOptions([]); return }
        let (_,q) = questions[currentQuestionIndex]
        if touchBarEnabled && q.type.contains("2choice") {
            let options = ((q.checkanswers ?? []) + (q.wronganswers ?? []))
            nsViewController.updateOptions(options)
        } else { nsViewController.updateOptions([]) }
    }
}

fileprivate class TouchBarHostingController:NSViewController,NSTouchBarDelegate {
    private var options:[String] = []
    var onSelect:((String)->Void)?
    var onSubmit:(()->Void)?

    private func optionIdentifier(index:Int)->NSTouchBarItem.Identifier {
        return NSTouchBarItem.Identifier("com.shoquiz.option.\(index)")
    }
    private var submitIdentifier:NSTouchBarItem.Identifier { NSTouchBarItem.Identifier("com.shoquiz.submit") }

    override func viewDidAppear() {
        super.viewDidAppear()
        self.view.window?.makeFirstResponder(self)
        self.touchBar = makeTouchBar()
        self.view.window?.touchBar = self.touchBar
    }

    override var acceptsFirstResponder: Bool { true }

    func updateOptions(_ newOptions:[String]) {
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
        tb.defaultItemIdentifiers = options.indices.map{optionIdentifier(index:$0)} + [submitIdentifier]
        return tb
    }

    func touchBar(_ touchBar:NSTouchBar, makeItemForIdentifier identifier:NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        if identifier == submitIdentifier {
            let item = NSCustomTouchBarItem(identifier: identifier)
            let btn = NSButton(title:"Submit", target:self, action:#selector(submitTapped(_:)))
            btn.bezelColor = NSColor.systemBlue
            item.view = btn
            return item
        }

        if identifier.rawValue.hasPrefix("com.shoquiz.option.") {
            guard let idxString = identifier.rawValue.split(separator:".").last,
                  let idx = Int(idxString), idx<options.count else { return nil }
            let item = NSCustomTouchBarItem(identifier: identifier)
            let btn = NSButton(title: options[idx], target: self, action: #selector(optionTapped(_:)))
            btn.tag = idx
            btn.setButtonType(.momentaryPushIn)
            item.view = btn
            return item
        }
        return nil
    }

    @objc private func optionTapped(_ sender:NSButton){ onSelect?(options[sender.tag]) }
    @objc private func submitTapped(_ sender:NSButton){ onSubmit?() }
}
#endif

// MARK: - SettingsView
struct SettingsView: View {
    @ObservedObject var settings: Settings
    @Environment(\.presentationMode) var presentationMode

    var body: some View {
        VStack(spacing: 20) {
            Toggle("Enable Touch Bar", isOn: $settings.touchBarEnabled).frame(width:250)

            Picker("App Icon", selection: $settings.selectedAppIcon) {
                Text("Default").tag("AppIcon")
                Text("Touch Bar Icon").tag("TBAppIcon")
            }
            .pickerStyle(.radioGroup)
            .frame(width:250)

            Button("Save & Close") {
                settings.save()
                presentationMode.wrappedValue.dismiss()
            }
        }
        .padding()
        .frame(width:300,height:200)
    }
}

// MARK: - Hex Color Helper
extension Color {
    init(hex:String) {
        let scanner = Scanner(string: hex)
        scanner.currentIndex = hex.startIndex
        var rgb:UInt64 = 0
        scanner.scanHexInt64(&rgb)
        let r = Double((rgb & 0xFF0000)>>16)/255
        let g = Double((rgb & 0x00FF00)>>8)/255
        let b = Double(rgb & 0x0000FF)/255
        self.init(red:r,green:g,blue:b)
    }
}

// MARK: - App Entry
@main
struct ShoquizApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}
