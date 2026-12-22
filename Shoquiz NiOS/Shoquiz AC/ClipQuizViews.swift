//
//  ClipQuizViews.swift
//  ClipQuizViews
//
//  Created by kat.
//
import SwiftUI
import UIKit

/// App Clip copy of the app's quiz and study surfaces. Keep view styling and
/// interaction changes in step with `ContentView NiOS.swift`.
struct ClipSessionView: View {
    let quiz: ClipQuiz
    let kind: ClipSessionKind
    let flashcards: Bool

    @Environment(\.dismiss) private var dismiss
    @FocusState private var answerFocused: Bool
    @State private var questions: [ClipQuestion]
    @State private var shuffleQuestions = true
    @State private var timerEnabled = false
    @State private var timerChoice = "10 min"
    @State private var customMinutes = 15
    @State private var examLock = false
    @State private var started = false
    @State private var index = 0
    @State private var response = ""
    @State private var finished = false
    @State private var results: [ClipQuizResult] = []
    @State private var wrongCounts: [String: Int] = [:]
    @State private var flippedCards: Set<String> = []
    @State private var studyPage = 0
    @State private var secondsRemaining = 0
    @State private var countdownTask: Task<Void, Never>?
    @State private var optionsAppeared = false
    @State private var currentOptions: [String] = []
    @State private var wrongShake: CGFloat = 0
    @State private var showCorrectBurst = false
    @State private var showExitConfirmation = false
    @State private var showFullApp = false

    init(quiz: ClipQuiz, kind: ClipSessionKind, flashcards: Bool) {
        self.quiz = quiz
        self.kind = kind
        self.flashcards = flashcards
        _questions = State(initialValue: quiz.questions)
    }

    private var currentQuestion: ClipQuestion { questions[index] }
    private var studyQuestions: [ClipQuestion] { quiz.questions.filter { !$0.type.contains("explain") } }
    private var progress: Double { questions.isEmpty ? 0 : Double(index) / Double(questions.count) }
    private var scoreRatio: Double {
        results.isEmpty ? 0 : Double(results.filter(\.isCorrect).count) / Double(results.count)
    }

    var body: some View {
        NavigationView {
            Group {
                if kind == .study {
                    studyContent
                } else if !started {
                    quizStartScreen
                } else {
                    quizBody
                }
            }
            .navigationTitle(quiz.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    if kind == .study || !started || finished {
                        Button("Done") {
                            countdownTask?.cancel()
                            dismiss()
                        }
                    } else {
                        Button("Exit", role: .destructive) {
                            showExitConfirmation = true
                        }
                        .confirmationDialog("Exit Quiz?", isPresented: $showExitConfirmation, titleVisibility: .visible) {
                            Button("Exit Quiz", role: .destructive) {
                                countdownTask?.cancel()
                                dismiss()
                            }
                            Button("Cancel", role: .cancel) { }
                        } message: {
                            Text("Are you sure you want to leave this quiz?")
                        }
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
        .interactiveDismissDisabled(kind == .quiz && started && !finished)
        .sheet(isPresented: $showFullApp) { ClipFullAppView() }
        .onChange(of: finished) { isFinished in
            if isFinished && kind == .quiz { showFullApp = true }
        }
        .onDisappear { countdownTask?.cancel() }
    }

    private var quizStartScreen: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                Text(quiz.title)
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                Text("\(quiz.questions.count) question\(quiz.questions.count == 1 ? "" : "s")")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 24)
            .padding(.bottom, 8)

            Form {
                Toggle("Shuffle Questions", isOn: $shuffleQuestions)
                Toggle("Enable Timer", isOn: $timerEnabled)
                if timerEnabled {
                    Picker("Duration", selection: $timerChoice) {
                        Text("10 min").tag("10 min")
                        Text("20 min").tag("20 min")
                        Text("Custom").tag("Custom")
                    }
                    .pickerStyle(.segmented)
                    if timerChoice == "Custom" {
                        Stepper("\(customMinutes) minute\(customMinutes == 1 ? "" : "s")", value: $customMinutes, in: 1...180)
                    }
                }
                Toggle("Exam Lock", isOn: $examLock)
            }

            Group {
                if #available(iOS 26.0, *) {
                    startButton.buttonStyle(.glassProminent)
                } else {
                    startButton.buttonStyle(.borderedProminent)
                }
            }
        }
    }

    private var startButton: some View {
        Button {
            questions = quiz.questions
            if shuffleQuestions { questions.shuffle() }
            started = true
            if timerEnabled { startTimer() }
        } label: {
            Text("Start Quiz")
                .font(.headline)
                .frame(maxWidth: .infinity)
        }
        .controlSize(.large)
        .padding(.horizontal, 40)
        .padding(.bottom, 24)
        .disabled(questions.isEmpty)
    }

    private var quizBody: some View {
        GeometryReader { _ in
            VStack(spacing: 20) {
                if !questions.isEmpty {
                    if index < questions.count {
                        quizProgressHeader
                    } else {
                        quizProgressHeader
                    }
                }
                if index < questions.count && !finished {
                    quizQuestionAndAnswer
                    quizSubmitControl
                } else {
                    resultsContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onChange(of: index) { _ in
            optionsAppeared = false
            response = ""
            withAnimation { optionsAppeared = true }
            focusAnswerForCurrentQuestion()
        }
    }

    private var quizProgressHeader: some View {
        VStack(spacing: 8) {
            HStack {
                Text("\(min(index + 1, questions.count))")
                    .font(.headline)
                    .contentTransition(.numericText())
                    .animation(.spring, value: index)
                Spacer()
                Text("\(questions.count)").font(.headline)
            }

            if timerEnabled && started && !finished {
                Text(String(format: "%02d:%02d", secondsRemaining / 60, secondsRemaining % 60))
                    .font(.title3.monospacedDigit().bold())
                    .foregroundStyle(secondsRemaining <= 30 ? .red : .primary)
                    .scaleEffect(ClipAB.engagement && secondsRemaining <= 10 ? 1.1 : 1.0)
                    .animation(
                        ClipAB.engagement && secondsRemaining <= 10
                            ? .easeInOut(duration: 0.5).repeatForever(autoreverses: true)
                            : .default,
                        value: secondsRemaining <= 10
                    )
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(.tertiary)
                    Capsule()
                        .fill(LinearGradient(colors: [.accentColor, .accentColor.opacity(0.6)], startPoint: .leading, endPoint: .trailing))
                        .frame(width: geometry.size.width * progress)
                        .shadow(color: ClipAB.engagement ? .accentColor.opacity(0.5) : .clear, radius: ClipAB.engagement ? 6 : 0)
                        .animation(.spring(response: 0.5, dampingFraction: 0.8), value: index)
                }
            }
            .frame(height: ClipAB.engagement ? 12 : 10)
        }
        .padding(.horizontal)
    }

    private var quizQuestionAndAnswer: some View {
        VStack(spacing: 20) {
            questionPresentation
            answerInput
        }
        .id(index)
        .onAppear(perform: focusAnswerForCurrentQuestion)
        .transition(ClipAB.engagement ? .asymmetric(
            insertion: .move(edge: .trailing).combined(with: .opacity),
            removal: .move(edge: .leading).combined(with: .opacity)
        ) : .identity)
        .offset(x: wrongShake)
    }

    private var questionPresentation: some View {
        VStack(spacing: 20) {
            if currentQuestion.type.contains("blank") {
                (Text(currentQuestion.blankStart)
                 + Text("  ▁▁▁▁▁  ").foregroundColor(.accentColor)
                 + Text(currentQuestion.blankEnd))
            } else {
                Text(currentQuestion.prompt)
            }
        }
        .font(.title2)
        .multilineTextAlignment(.center)
        .padding(.horizontal)
    }

    @ViewBuilder
    private var answerInput: some View {
        VStack(spacing: 20) {
            if currentQuestion.type.contains("explain") {
                TextEditor(text: $response)
                    .frame(width: 300, height: 150)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.3)))
                    .overlay(alignment: .topLeading) {
                        if response.isEmpty {
                            Text("Explain your answer")
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 8)
                                .allowsHitTesting(false)
                        }
                    }
                    .focused($answerFocused)
            } else if currentQuestion.type.contains("typed") {
                TextField("Answer", text: $response)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 300)
                    .focused($answerFocused)
                    .submitLabel(.done)
                    .onSubmit(submitTapped)
            } else if currentQuestion.type.contains("blank") {
                TextField("Fill in the blank", text: $response)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 300)
                    .focused($answerFocused)
                    .submitLabel(.done)
                    .onSubmit(submitTapped)
            } else if currentQuestion.type.contains("html") {
                TextEditor(text: $response)
                    .font(.system(.body, design: .monospaced))
                    .frame(width: 300, height: 200)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.3)))
                    .overlay(alignment: .topLeading) {
                        if response.isEmpty {
                            Text("Write your HTML/CSS/JS here")
                                .foregroundStyle(.secondary).padding(8).allowsHitTesting(false)
                        }
                    }
                    .focused($answerFocused)
            } else {
                let options = currentOptions
                VStack(spacing: 12) {
                    ForEach(Array(options.enumerated()), id: \.element) { optionIndex, option in
                        let selected = response == option
                        Group {
                            if selected {
                                Button { selectOption(option) } label: { optionLabel(option, selected: true) }
                                    .buttonStyle(ClipPulseSubmitStyle())
                                    .controlSize(.regular)
                            } else if #available(iOS 26.0, *) {
                                Button { selectOption(option) } label: { optionLabel(option, selected: false) }
                                    .buttonStyle(.glass)
                                    .controlSize(.regular)
                            } else {
                                Button { selectOption(option) } label: { optionLabel(option, selected: false) }
                                    .buttonStyle(.bordered)
                                    .controlSize(.regular)
                            }
                        }
                        .scaleEffect(ClipAB.engagement && selected ? 1.03 : 1.0)
                        .opacity(ClipAB.engagement ? (optionsAppeared ? 1 : 0) : 1)
                        .offset(y: ClipAB.engagement ? (optionsAppeared ? 0 : 12) : 0)
                        .animation(
                            ClipAB.engagement
                                ? .spring(response: 0.4, dampingFraction: 0.75).delay(Double(optionIndex) * 0.06)
                                : .default,
                            value: optionsAppeared
                        )
                    }
                }
                .padding(.horizontal)
                .onAppear {
                    if currentOptions.isEmpty { currentOptions = currentQuestion.options.shuffled() }
                    optionsAppeared = false
                    withAnimation { optionsAppeared = true }
                }
            }
        }
        .onChange(of: index) { _ in currentOptions = currentQuestion.options.shuffled() }
    }

    private func optionLabel(_ option: String, selected: Bool) -> some View {
        HStack {
            Text(option).font(.body).frame(maxWidth: .infinity)
            Spacer()
            if selected && ClipAB.engagement {
                Image(systemName: "checkmark.circle.fill").transition(.scale.combined(with: .opacity))
            }
        }
    }

    private var quizSubmitControl: some View {
        Group {
            if ClipAB.engagement {
                Button("Submit", action: submitTapped)
                    .buttonStyle(ClipPulseSubmitStyle())
                    .controlSize(.regular)
            } else if #available(iOS 26.0, *) {
                Button("Submit", action: submitTapped).buttonStyle(.glassProminent)
            } else {
                Button("Submit", action: submitTapped).buttonStyle(.bordered)
            }
        }
        .overlay {
            if ClipAB.engagement && showCorrectBurst {
                ClipCorrectBurstView().allowsHitTesting(false).transition(.opacity)
            }
        }
    }

    private var resultsContent: some View {
        ScrollView {
            VStack(spacing: 16) {
                if ClipAB.engagement {
                    ZStack {
                        Circle().stroke(.tertiary, lineWidth: 14)
                        Circle().trim(from: 0, to: scoreRatio)
                            .stroke(AngularGradient(colors: [.accentColor, .green], center: .center), style: StrokeStyle(lineWidth: 14, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(.spring(response: 1, dampingFraction: 0.8), value: scoreRatio)
                        Text("\(Int(scoreRatio * 100))%")
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .contentTransition(.numericText())
                    }
                    .frame(width: 140, height: 140)
                    .padding(.top, 8)
                }
                Text("Your Results").font(.largeTitle.bold())

                let missed = results.filter { !$0.isCorrect }
                if !missed.isEmpty {
                    Button("Redo Missed (\(missed.count))") {
                        questions = missed.map(\.question)
                        results = []
                        index = 0
                        finished = false
                        response = ""
                    }
                    .buttonStyle(ClipPulseSubmitStyle())
                    .padding(.bottom, 8)
                }

                ForEach(Array(results.enumerated()), id: \.element.id) { resultIndex, result in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(result.question.id).bold()
                        Text("You: \(result.response)")
                            .foregroundStyle(result.isCorrect ? .green : .red)
                        Text("Correct: \(result.question.correctAnswers.joined(separator: ", "))")
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14).fill(.thinMaterial))
                    .padding(.horizontal, ClipAB.engagement ? 16 : 0)
                    .opacity(ClipAB.engagement ? (optionsAppeared ? 1 : 0) : 1)
                    .offset(y: ClipAB.engagement ? (optionsAppeared ? 0 : 10) : 0)
                    .animation(
                        ClipAB.engagement
                            ? .spring(response: 0.4, dampingFraction: 0.8).delay(Double(resultIndex) * 0.05)
                            : .default,
                        value: optionsAppeared
                    )
                }
            }
            .padding()
        }
        .onAppear {
            optionsAppeared = false
            withAnimation { optionsAppeared = true }
        }
    }

    private var studyContent: some View {
        Group {
            if studyQuestions.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "book").font(.system(size: 40)).foregroundStyle(.secondary)
                    Text("No Quiz Loaded").font(.headline)
                    Text("Load a quiz from the Library.").font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
            } else if flashcards {
                TabView(selection: $studyPage) {
                    ForEach(Array(studyQuestions.enumerated()), id: \.element.id) { page, question in
                        flashcard(question).tag(page)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
            } else {
                List {
                    ForEach(studyQuestions) { question in
                        Section(question.id) {
                            Text(question.studyAnswer)
                        }
                    }
                }
            }
        }
    }

    private func flashcard(_ question: ClipQuestion) -> some View {
        let flipped = flippedCards.contains(question.id)
        return ZStack {
            VStack(spacing: 20) {
                Text("Question").font(.caption.bold()).foregroundStyle(.secondary)
                Text(question.id).font(.title2.bold()).multilineTextAlignment(.center)
            }
            .opacity(flipped ? 0 : 1)
            VStack(spacing: 20) {
                Text("Answer").font(.caption.bold()).foregroundStyle(.secondary)
                Text(question.studyAnswer).font(.title3).multilineTextAlignment(.center).padding()
            }
            .opacity(flipped ? 1 : 0)
            .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 400)
        .padding()
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .padding()
        .rotation3DEffect(.degrees(flipped ? 180 : 0), axis: (x: 0, y: 1, z: 0))
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) {
                if flipped { flippedCards.remove(question.id) }
                else { flippedCards.insert(question.id) }
            }
        }
    }

    private func selectOption(_ option: String) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.65)) { response = option }
        if ClipAB.engagement {
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.prepare()
            generator.impactOccurred()
        }
    }

    private func submitTapped() {
        guard index < questions.count else { return }
        let value = response.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        let wasCorrect = currentQuestion.correctAnswers.contains {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).localizedCaseInsensitiveCompare(value) == .orderedSame
        }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) {
            if examLock && !wasCorrect {
                wrongCounts[currentQuestion.id, default: 0] += 1
                questions.append(currentQuestion)
            } else {
                results.append(ClipQuizResult(question: currentQuestion, response: value, isCorrect: wasCorrect))
            }
        }
        if ClipAB.engagement {
            let feedback = UINotificationFeedbackGenerator()
            feedback.prepare()
            feedback.notificationOccurred(wasCorrect ? .success : .error)
        }
        if !wasCorrect {
            withAnimation(.default) { wrongShake = 12 }
            withAnimation(.spring(response: 0.25, dampingFraction: 0.3).delay(0.05)) { wrongShake = 0 }
        } else {
            showCorrectBurst = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { showCorrectBurst = false }
        }
        response = ""
        if index + 1 >= questions.count {
            finished = true
            countdownTask?.cancel()
        } else {
            index += 1
        }
    }

    private func focusAnswerForCurrentQuestion() {
        guard currentQuestion.isTextEntry else { return }
        DispatchQueue.main.async { answerFocused = true }
    }

    private func startTimer() {
        countdownTask?.cancel()
        let minutes = timerChoice == "Custom" ? customMinutes : (timerChoice == "20 min" ? 20 : 10)
        secondsRemaining = minutes * 60
        countdownTask = Task { @MainActor in
            while secondsRemaining > 0 && !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if !Task.isCancelled { secondsRemaining -= 1 }
            }
            if !Task.isCancelled { finished = true }
        }
    }
}

private struct ClipPulseSubmitStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Group {
            if #available(iOS 26.0, *) {
                configuration.label
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .foregroundStyle(.white)
                    .background {
                        Capsule().fill(.clear)
                            .glassEffect(.regular.tint(.accentColor).interactive())
                    }
            } else {
                configuration.label
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(LinearGradient(colors: [.accentColor, .accentColor.opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing)))
                    .foregroundStyle(.white)
            }
        }
        .scaleEffect(configuration.isPressed ? 0.94 : 1)
        .shadow(color: .accentColor.opacity(0.4), radius: configuration.isPressed ? 2 : 8, y: 4)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

private struct ClipCorrectBurstView: View {
    @State private var animate = false
    private let particleCount = 10
    private let colors: [Color] = [.yellow, .green, .accentColor, .orange]

    var body: some View {
        ZStack {
            ForEach(0..<particleCount, id: \.self) { index in
                let angle = Double(index) / Double(particleCount) * 2 * .pi
                Circle()
                    .fill(colors[index % colors.count])
                    .frame(width: 6, height: 6)
                    .offset(x: animate ? cos(angle) * 50 : 0, y: animate ? sin(angle) * 50 : 0)
                    .opacity(animate ? 0 : 1)
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.6)) { animate = true }
        }
    }
}
