//
//  ContentView.swift
//  ShoQuiz NiOS
//

import SwiftUI
import UniformTypeIdentifiers
import Combine

// MARK: - UTType extension
extension UTType {
    static let shoquiz = UTType(importedAs: "com.example.shoquiz")
    static let shoquizn = UTType(importedAs: "com.example.shoquizn")
}

// MARK: - Data Models
struct ShoQuizData: Codable {
    var questions: [String: Question]

    struct Question: Codable {
        var type: [String]        // ["typed"] or ["2choice"]
        var prompts: [String]
        var answers: [String]?       // typed answers
        var checkanswers: [String]?  // 2choice correct
        var wronganswers: [String]?  // 2choice wrong
    }
}

// MARK: - Quiz State
class QuizState: ObservableObject {
    @Published var questions: [(String, ShoQuizData.Question)] = []
    @Published var currentIndex: Int = 0
    @Published var userAnswer: String = ""
    @Published var incorrectAnswers: [String: (String, [String])] = [:]
    var isComplete: Bool { currentIndex >= questions.count }
}

// MARK: - ContentView
struct ContentView: View {
    @State private var quizFiles: [URL] = []
    @State private var selectedFile: URL?
    @State private var data: ShoQuizData?
    @State private var showingImporter = false

    @State private var mode: Mode = .launcher
    @StateObject private var quizState = QuizState()
    @State private var showingError = false
    @State private var errorMessage = ""

    enum Mode { case launcher, study, quiz, results }

    var body: some View {
        ZStack {
            AngularGradient(
                colors: [Color(red: 148/255, green: 120/255, blue: 156/255),
                         Color(red: 68/255, green: 215/255, blue: 182/255),
                         Color(red: 255/255, green: 248/255, blue: 230/255)],
                center: .center
            )
            .ignoresSafeArea()

            VStack {
                switch mode {
                case .launcher: launcherView
                case .study: studyView
                case .quiz: quizView
                case .results: resultsView
                }
            }
            .padding()
        }
        .onAppear(perform: loadLocalFiles)
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: [.shoquiz, .shoquizn],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls): if let url = urls.first { importFile(url) }
            case .failure(let err): showError(err.localizedDescription)
            }
        }
        .alert("Error", isPresented: $showingError) {
            Button("OK") {}
        } message: { Text(errorMessage) }
    }

    // MARK: - Launcher
    var launcherView: some View {
        VStack {
            HStack {
                Text("ShoQuiz Launcher").font(.largeTitle.bold())
                Spacer()
                Button(action: { showingImporter = true }) {
                    Image(systemName: "plus.circle.fill").font(.title)
                }
                .buttonStyle(.plain)
            }.padding(.bottom, 20)

            if quizFiles.isEmpty {
                Text("No Shoquiz files found.\nTap + to import.")
                    .multilineTextAlignment(.center)
                    .foregroundColor(.gray)
            } else {
                Picker("Select Shoquiz File", selection: $selectedFile) {
                    ForEach(quizFiles, id: \.self) { file in
                        Text(file.lastPathComponent).tag(Optional(file))
                    }
                }
                .pickerStyle(.wheel)
                .frame(height: 150)
                .onChange(of: selectedFile) { newValue in
                    if let file = newValue { loadFile(file) }
                }
            }

            if let selectedFile {
                HStack(spacing: 20) {
                    Button("Study Mode") { mode = .study }
                        .buttonStyle(.borderedProminent)
                    Button("Quiz Mode") { setupQuiz(); mode = .quiz }
                        .buttonStyle(.bordered)
                }.padding(.top, 30)
            }
        }
        .frame(maxHeight: .infinity)
    }

    // MARK: - Study View
    var studyView: some View {
        VStack {
            ScrollView {
                ForEach(data?.questions.sorted(by: { $0.key < $1.key }) ?? [], id: \.key) { key, q in
                    VStack(alignment: .center) {
                        Text(key).font(.headline)
                        Text(q.prompts.joined(separator: ", "))
                        if q.type.contains("typed"), let a = q.answers {
                            Text(a.joined(separator: ", ")).foregroundColor(.secondary)
                        }
                        if q.type.contains("2choice"), let a = q.checkanswers {
                            Text(a.joined(separator: ", ")).foregroundColor(.secondary)
                        }
                    }.padding()
                }
            }
            Button("Back") { mode = .launcher }
                .buttonStyle(.borderedProminent)
                .padding(.top, 20)
        }
    }

    // MARK: - Quiz View
    var quizView: some View {
        VStack {
            if quizState.isComplete {
                Button("View Results") { mode = .results }
                    .buttonStyle(.borderedProminent)
            } else if let (key, q) = quizState.questions[safe: quizState.currentIndex] {
                VStack(spacing: 20) {
                    Text(q.prompts.randomElement() ?? "").font(.headline).multilineTextAlignment(.center)

                    if q.type.contains("typed") {
                        TextField("Your answer", text: $quizState.userAnswer)
                            .textFieldStyle(.roundedBorder)
                            .padding(.horizontal)
                        Button("Submit") { submitAnswer(key, q) }
                            .buttonStyle(.borderedProminent)
                    } else if q.type.contains("2choice") {
                        let correct = q.checkanswers ?? []
                        let wrong = q.wronganswers ?? []
                        let options = (correct + wrong).shuffled()
                        VStack {
                            ForEach(options, id: \.self) { opt in
                                Button(opt) {
                                    quizState.userAnswer = opt
                                    submitAnswer(key, q)
                                }
                                .buttonStyle(.borderedProminent)
                            }
                        }
                    }
                }.padding()
            }
            Button("Quit") { mode = .launcher }
                .buttonStyle(.bordered)
                .padding(.top, 20)
        }
    }

    // MARK: - Results View
    var resultsView: some View {
        VStack {
            if quizState.incorrectAnswers.isEmpty {
                Text("Perfect score! Great job!").font(.title2.bold()).foregroundColor(.green)
            } else {
                ScrollView {
                    ForEach(quizState.incorrectAnswers.sorted(by: { $0.key < $1.key }), id: \.key) { key, value in
                        VStack(alignment: .center) {
                            Text(key).font(.headline)
                            Text("You said: \(value.0)")
                            Text("Correct: \(value.1.joined(separator: ", "))")
                                .foregroundColor(.secondary)
                        }.padding()
                    }
                }
            }
            HStack(spacing: 20) {
                Button("Back") { mode = .launcher }.buttonStyle(.borderedProminent)
            }.padding(.top, 20)
        }
    }

    // MARK: - File / Quiz Logic
    func loadLocalFiles() {
        let fm = FileManager.default
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first!
        if let files = try? fm.contentsOfDirectory(at: docs, includingPropertiesForKeys: nil) {
            quizFiles = files.filter { ["shoquiz", "shoquizn"].contains($0.pathExtension) }
        }
    }

    func importFile(_ url: URL) {
        let fm = FileManager.default
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dest = docs.appendingPathComponent(url.lastPathComponent)
        do {
            if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
            try fm.copyItem(at: url, to: dest)
            loadLocalFiles()
            selectedFile = dest
            loadFile(dest)
        } catch { showError(error.localizedDescription) }
    }

    func loadFile(_ url: URL) {
        do {
            let raw = try Data(contentsOf: url)
            data = try JSONDecoder().decode(ShoQuizData.self, from: raw)
        } catch { showError("Could not decode file") }
    }

    func showError(_ msg: String) { errorMessage = msg; showingError = true }

    func setupQuiz() {
        guard let data else { return }
        quizState.questions = Array(data.questions).shuffled()
        quizState.currentIndex = 0
        quizState.userAnswer = ""
        quizState.incorrectAnswers.removeAll()
    }

    func submitAnswer(_ key: String, _ q: ShoQuizData.Question) {
        let answer = quizState.userAnswer.trimmed.lowercased()
        var correct: [String] = []
        if q.type.contains("typed"), let a = q.answers { correct = a.map { $0.lowercased() } }
        if q.type.contains("2choice"), let a = q.checkanswers { correct = a.map { $0.lowercased() } }
        if !correct.contains(answer) { quizState.incorrectAnswers[key] = (answer, correct) }
        quizState.userAnswer = ""
        quizState.currentIndex += 1
    }
}

// MARK: - Helpers
extension String { var trimmed: String { self.trimmingCharacters(in: .whitespacesAndNewlines) } }

// MARK: - Safe array access
extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
