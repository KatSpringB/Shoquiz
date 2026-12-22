//
//  ContentView.swift
//  ShoQuiz
//

import SwiftUI
import UniformTypeIdentifiers

// MARK: - Custom File Type
extension UTType {
    static let shoquiz = UTType(importedAs: "com.example.shoquiz")
}

struct ShoQuizFile: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let url: URL
}

struct ShoQuizData: Codable {
    var questions: [String: Question]
    
    struct Question: Codable {
        var prompts: [String]
        var answers: [String]
    }
}

struct ContentView: View {
    @State private var quizFiles: [ShoQuizFile] = []
    @State private var selectedFile: ShoQuizFile?
    @State private var data: ShoQuizData?
    @State private var mode: Mode = .launcher
    @State private var quizState = QuizState()
    @State private var showingImporter = false
    
    enum Mode {
        case launcher, study, quiz, results
    }
    
    struct QuizState {
        var questions: [(String, ShoQuizData.Question)] = []
        var currentIndex: Int = 0
        var userAnswer: String = ""
        var incorrectAnswers: [String: (String, [String])] = [:]
        var isComplete: Bool { currentIndex >= questions.count }
    }
    
    var body: some View {
        ZStack {
            // Background gradient
            AngularGradient(
                colors: [
                    Color(red: 148/255, green: 120/255, blue: 156/255),
                    Color(red: 68/255, green: 215/255, blue: 182/255),
                    Color(red: 255/255, green: 248/255, blue: 230/255)
                ],
                center: .center
            )
            .ignoresSafeArea()

            VStack {
                switch mode {
                case .launcher:
                    launcherView
                case .study:
                    studyView
                case .quiz:
                    quizView
                case .results:
                    resultsView
                }
            }
            .padding()
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .onAppear(perform: loadShoquizFiles)
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: [.shoquiz],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let selectedURL = urls.first {
                    importShoquizFile(from: selectedURL)
                }
            case .failure(let error):
                print("Import failed: \(error.localizedDescription)")
            }
        }
    }
    
    // MARK: - Launcher
    var launcherView: some View {
        VStack {
            HStack {

                Button(action: { showingImporter = true }) {
                    Text("Add File")

                }
                .buttonStyle(.glass)
                .accessibilityLabel("Import Shoquiz File")
            }
            .padding(.bottom, 20)
            
            Spacer()
            
            if quizFiles.isEmpty {
                Text("No Shoquiz data found.\nTap + to import a .shoquiz file.")
                    .multilineTextAlignment(.center)
                    .foregroundColor(.gray)
            } else {
                Picker("Select Shoquiz File", selection: $selectedFile) {
                    ForEach(quizFiles) { file in
                        Text(file.name).tag(Optional(file))
                        
                    }
                }
                .pickerStyle(.wheel)
                .frame(height: 150)
                .onChange(of: selectedFile) { newValue in
                    if let file = newValue {
                        loadData(from: file)
                    }
                }
            }
            
            Spacer()
            
            if let selectedFile {
                HStack(spacing: 20) {
                    Button("Study Mode") {
                        loadData(from: selectedFile)
                        mode = .study
                    }
                    .buttonStyle(.borderedProminent)
                    
                    Button("Quiz Mode") {
                        loadData(from: selectedFile)
                        setupQuiz()
                        mode = .quiz
                    }
                    .buttonStyle(.bordered)
                }
                .padding(.bottom, 30)
            }
        }
        .frame(maxHeight: .infinity)
    }
    
    // MARK: - Study Mode
    var studyView: some View {
        VStack {
            Spacer()
            ScrollView {
                VStack(alignment: .center, spacing: 20) {
                    if let data {
                        ForEach(data.questions.sorted(by: { $0.key < $1.key }), id: \.key) { key, details in
                            VStack(alignment: .center) {
                                Text(key).font(.headline)
                                Text(details.answers.joined(separator: ", "))
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            Spacer()
            Button("Back") { mode = .launcher }
                .buttonStyle(.borderedProminent)
        }
        .frame(maxHeight: .infinity)
    }
    
    // MARK: - Quiz Mode
    var quizView: some View {
        VStack {
            Spacer()
            if quizState.isComplete {
                Button("View Results") { mode = .results }
                    .buttonStyle(.borderedProminent)
            } else if quizState.currentIndex < quizState.questions.count {
                let (shoresh, q) = quizState.questions[quizState.currentIndex]
                VStack(spacing: 20) {
                    Text(q.prompts.randomElement() ?? "")
                        .font(.headline)
                        .multilineTextAlignment(.center)
                    
                    TextField("Your answer", text: $quizState.userAnswer)
                        .textFieldStyle(.roundedBorder)
                        .padding()
                    
                    Button("Submit") { submitAnswer(shoresh, q) }
                        .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity)
            }
            Spacer()
            Button("Quit") { mode = .launcher }
                .buttonStyle(.bordered)
        }
        .frame(maxHeight: .infinity)
    }
    
    // MARK: - Results / Score Page
    var resultsView: some View {
        VStack {
            Spacer()
            ScrollView {
                VStack(alignment: .center, spacing: 15) {
                    if quizState.incorrectAnswers.isEmpty {
                        Text("Perfect score! Great job!")
                            .font(.title2.bold())
                            .foregroundColor(.green)
                            .multilineTextAlignment(.center)
                    } else {
                        Text("Incorrect Answers:")
                            .font(.title2.bold())
                            .multilineTextAlignment(.center)
                        ForEach(quizState.incorrectAnswers.sorted(by: { $0.key < $1.key }), id: \.key) { key, value in
                            VStack(alignment: .center) {
                                Text(key).font(.headline)
                                Text("You said: \(value.0)")
                                Text("Correct answers: \(value.1.joined(separator: ", "))")
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            Spacer()
            
            // Menu buttons
            HStack(spacing: 20) {
                Button("Back") { mode = .launcher }
                    .buttonStyle(.borderedProminent)
                Button("Menu") { mode = .launcher }
                    .buttonStyle(.bordered)
            }
        }
        .frame(maxHeight: .infinity)
    }
    
    // MARK: - Logic
    func loadShoquizFiles() {
        let fm = FileManager.default
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        if let files = try? fm.contentsOfDirectory(at: docs, includingPropertiesForKeys: nil) {
            quizFiles = files.filter { $0.pathExtension == "shoquiz" }
                .map { ShoQuizFile(name: $0.lastPathComponent, url: $0) }
        }
    }
    
    func loadData(from file: ShoQuizFile) {
        do {
            let data = try Data(contentsOf: file.url)
            self.data = try JSONDecoder().decode(ShoQuizData.self, from: data)
        } catch {
            print("Error loading \(file.name): \(error)")
        }
    }
    
    func importShoquizFile(from url: URL) {
        let fm = FileManager.default
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dest = docs.appendingPathComponent(url.lastPathComponent)
        
        let accessGranted = url.startAccessingSecurityScopedResource()
        defer { if accessGranted { url.stopAccessingSecurityScopedResource() } }
        
        do {
            if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
            try fm.copyItem(at: url, to: dest)
            loadShoquizFiles()
            
            if let imported = quizFiles.first(where: { $0.name == url.lastPathComponent }) {
                selectedFile = imported
                loadData(from: imported)
            }
            
            print("Imported \(url.lastPathComponent)")
        } catch {
            print("Failed to import quiz: \(error.localizedDescription)")
        }
    }
    
    func setupQuiz() {
        guard let data else { return }
        var shuffled = Array(data.questions)
        shuffled.shuffle()
        quizState = QuizState(questions: shuffled)
    }
    
    func submitAnswer(_ key: String, _ q: ShoQuizData.Question) {
        let answer = quizState.userAnswer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.answers.contains(where: { $0.lowercased() == answer }) {
            quizState.incorrectAnswers[key] = (answer, q.answers)
        }
        quizState.userAnswer = ""
        quizState.currentIndex += 1
    }
}

#Preview {
    ContentView()
}
