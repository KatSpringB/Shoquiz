//
//  TeachMeItem.swift
//  TeachMeItem
//
//  Created by kat on 11/17/26.
//

import Combine
import SwiftUI
import UIKit

// MARK: - Model

struct TeachMeItem: Identifiable {
    let id = UUID()
    let question: String
    let yourAnswer: String?      // nil when we don't have the student's answer
    let correctAnswer: String
}

enum TeachMeMode: Hashable {
    case missed
    case wholeQuiz
}

enum TeachMeAvailability {
    static var isAvailable: Bool { ShoquizAI.isAvailable }
}

struct TeachMeMessage: Identifiable {
    let id = UUID()
    let isUser: Bool
    var text: String
    var isNote = false           // small centered divider, not a chat bubble
}

// MARK: - View Model

@MainActor
final class TeachMeViewModel: ObservableObject {
    @Published var messages: [TeachMeMessage] = []
    @Published var input = ""
    @Published var isResponding = false
    @Published var errorMessage: String? = nil
    @Published var index = 0
    @Published var finished = false

    let mode: TeachMeMode
    let quizTitle: String
    let userName: String
    let examDate: Date?
    
    private let items: [TeachMeItem]
    private let systemPrompt: String
    private var conversationHistory: [ShoquizAIMessage] = []
    private var started = false
    private let hasPrelude: Bool

    var totalCount: Int { items.count }
    var isLastQuestion: Bool { index + 1 >= items.count }

    init(
        items: [TeachMeItem],
        mode: TeachMeMode,
        quizTitle: String,
        userName: String,
        examDate: Date?,
        prelude: [TeachMeMessage] = []
    ) {
        let cleanName = String(
            userName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40)
        )
        self.items = items
        self.mode = mode
        self.quizTitle = quizTitle
        self.userName = cleanName
        self.examDate = examDate
        self.hasPrelude = !prelude.isEmpty
        self.systemPrompt = Self.instructions(mode: mode, title: quizTitle, name: cleanName)
        self.messages = prelude
    }

    private static func instructions(mode: TeachMeMode, title: String, name: String) -> String {
        let context: String
        switch mode {
        case .missed:
            context = "The student missed some questions on a quiz and wants to understand them."
        case .wholeQuiz:
            let quiz = title.isEmpty ? "a quiz" : "the quiz \"\(title)\""
            context = "The student is studying \(quiz) and wants to be able to answer every question confidently."
        }

        let nameLine = name.isEmpty
        ? ""
        : "\nThe student's name is \(name). Use their name now and then to keep it personal, but not in every message."

        return """
        You are a friendly, patient tutor inside a quiz app. \(context)\(nameLine)

        Each lesson message gives you ONE question from their quiz with its \
        correct answer, and sometimes what the student answered.

        How to teach:
        - Briefly explain why the correct answer is right. If the student's \
        answer is given and was wrong, point out what likely went wrong.
        - Give a short tip or example to help it stick.
        - Then ask ONE quick check question and wait for their reply.
        - Treat the "Correct answer" as the truth for this quiz.
        - Keep replies short (under ~120 words). Plain, encouraging tone.
        - Answer follow-up questions about this question. If they go \
        off-topic, gently steer back.
        """
    }

    private static func trim(_ s: String, _ max: Int = 300) -> String {
        s.count > max ? String(s.prefix(max)) + "…" : s
    }

    private func lessonPrompt(for item: TeachMeItem) -> String {
        var s: String
        if index == 0 && !hasPrelude {
            let hi = userName.isEmpty ? "a quick hi" : "a quick hi to \(userName)"
            s = "Say \(hi), then teach me this question.\n\n"
        } else {
            s = "Teach me this question.\n\n"
        }
        s += "Question: \(Self.trim(item.question))\n"
        if let answered = item.yourAnswer {
            s += "Student answered: \(Self.trim(answered.isEmpty ? "(blank)" : answered))\n"
        }
        s += "Correct answer: \(Self.trim(item.correctAnswer))"
        return s
    }

    // MARK: Flow

    private func note(_ text: String) {
        messages.append(TeachMeMessage(isUser: false, text: text, isNote: true))
    }

    func start() async {
        guard !started, !items.isEmpty else { return }
        started = true
        note("Question 1 of \(items.count)")
        await teachCurrent()
    }

    func nextQuestion() async {
        guard !isResponding, !finished else { return }

        if isLastQuestion {
            await finish()
            return
        }

        index += 1
        note("Question \(index + 1) of \(items.count)")
        await teachCurrent()
    }

    private func teachCurrent() async {
        guard index < items.count else { return }
        let item = items[index]

        // Keep follow-up context within this question; each lesson starts fresh.
        conversationHistory = []

        await respond(
            to: lessonPrompt(for: item),
            showUser: false
        )
    }

    // MARK: Goodbye

    /// "📅 Your exam is on Friday, November 20. Good luck, Kat!"
    /// nil when there's no exam, or the exam day has already passed.
    /// Built in code (not by the model) so the date is always exactly right.
    private var examLine: String? {
        guard let exam = examDate else { return nil }

        let cal = Calendar.current
        let examDay = cal.startOfDay(for: exam)
        let today = cal.startOfDay(for: Date())
        guard examDay >= today else { return nil }   // exam day passed: say nothing

        let when: String
        if cal.isDateInToday(exam) {
            when = "today"
        } else if cal.isDateInTomorrow(exam) {
            when = "tomorrow"
        } else {
            when = "on " + exam.formatted(.dateTime.weekday(.wide).month(.wide).day())
        }

        let who = userName.isEmpty ? "" : ", \(userName)"
        return "📅 Your exam is \(when). Good luck\(who)! 🍀"
    }

    private var fallbackGoodbye: String {
        let n = items.count
        let who = userName.isEmpty ? "" : ", \(userName)"
        return "Great work\(who)! You made it through all \(n) question\(n == 1 ? "" : "s"). Keep it up! 👋"
    }

    private func finish() async {
        finished = true
        isResponding = true
        defer { isResponding = false }

        note("That's everything. Nice work! 🎉")

        let reply = TeachMeMessage(isUser: false, text: "")
        messages.append(reply)

        let goodbyeInstructions = """
            You are a warm, encouraging tutor inside a quiz app. The student \
            just finished a study session. Write a short goodbye message: \
            congratulate them and give one line of encouragement. Under 40 \
            words. Do NOT ask a question. Do NOT mention exams, tests or dates.
            """

        let who = userName.isEmpty
        ? ""
        : " The student's name is \(userName). Start the message with their name, like \"Great job, \(userName)!\""
        let quiz = quizTitle.isEmpty ? "" : " They were studying \"\(quizTitle)\"."
        let n = items.count
        let prompt = "The student just finished \(n) question\(n == 1 ? "" : "s").\(quiz)\(who) Say goodbye."

        do {
            let response = try await ShoquizAI.complete(
                system: goodbyeInstructions,
                prompt: prompt,
                history: conversationHistory
            )
            update(reply.id, response)
        } catch {
            update(reply.id, fallbackGoodbye)
        }

        let current = (messages.first(where: { $0.id == reply.id })?.text ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if current.isEmpty {
            // Guardrails or any other failure: never leave her without a goodbye.
            update(reply.id, fallbackGoodbye)
        } else if !userName.isEmpty,
                  !current.localizedCaseInsensitiveContains(userName) {
            // The model left the name out: add it ourselves.
            update(reply.id, "Great job, \(userName)! " + current)
        }

        // Exam reminder as its own message, after the goodbye.
        if let line = examLine {
            messages.append(TeachMeMessage(isUser: false, text: line))
        }
    }

    // MARK: Sending

    func send(_ text: String? = nil) async {
        let t = (text ?? input).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !isResponding else { return }
        input = ""
        await respond(to: t, showUser: true)
    }

    // MARK: Responding

    private func update(_ id: UUID, _ text: String) {
        if let i = messages.firstIndex(where: { $0.id == id }) {
            messages[i].text = text
        }
    }

    private func remove(_ id: UUID) {
        messages.removeAll { $0.id == id }
    }

    private func respond(to prompt: String, showUser: Bool) async {
        isResponding = true
        defer { isResponding = false }

        let history = conversationHistory
        if showUser { messages.append(TeachMeMessage(isUser: true, text: prompt)) }
        let reply = TeachMeMessage(isUser: false, text: "")
        messages.append(reply)

        do {
            let answer = try await ShoquizAI.complete(
                system: systemPrompt,
                prompt: prompt,
                history: history
            )
            update(reply.id, answer)
            conversationHistory.append(ShoquizAIMessage(role: .user, text: prompt))
            conversationHistory.append(ShoquizAIMessage(role: .assistant, text: answer))
        } catch {
            remove(reply.id)
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Outer view (mode switcher)

@available(iOS 16.0, *)
struct TeachMeView: View {
    let missed: [TeachMeItem]
    let whole: [TeachMeItem]
    let quizTitle: String
    let userName: String
    let examDate: Date?
    let showsDone: Bool

    @State private var mode: TeachMeMode
    @Environment(\.dismiss) private var dismiss

    init(
        missed: [TeachMeItem],
        whole: [TeachMeItem],
        startWith: TeachMeMode,
        quizTitle: String = "",
        userName: String = "",
        examDate: Date? = nil,
        showsDone: Bool = true
    ) {
        self.missed = missed
        self.whole = whole
        self.quizTitle = quizTitle
        self.userName = userName
        self.examDate = examDate
        self.showsDone = showsDone

        var start = startWith
        if start == .missed && missed.isEmpty { start = .wholeQuiz }
        if start == .wholeQuiz && whole.isEmpty { start = .missed }
        _mode = State(initialValue: start)
    }

    private var hasBoth: Bool { !missed.isEmpty && !whole.isEmpty }

    var body: some View {
        NavigationStack {
            TeachMeChatView(
                items: mode == .missed ? missed : whole,
                mode: mode,
                quizTitle: quizTitle,
                userName: userName,
                examDate: examDate
            )
            .id(mode)   // fresh chat when you switch
            .navigationTitle("Teach Me")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if hasBoth {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Menu {
                            Picker("Teach", selection: $mode) {
                                Label("Missed (\(missed.count))", systemImage: "xmark.circle")
                                    .tag(TeachMeMode.missed)
                                Label("Whole Quiz", systemImage: "list.bullet")
                                    .tag(TeachMeMode.wholeQuiz)
                            }
                            .pickerStyle(.menu)
                        } label: {
                            Image(systemName: "line.3.horizontal.decrease.circle")
                        }
                    }
                }

                if showsDone {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Done") { dismiss() }
                    }
                }
            }
        }
    }
}

// MARK: - Chat view

@available(iOS 16.0, *)
struct TeachMeChatView: View {
    @StateObject private var model: TeachMeViewModel
    private let showIntro: Bool
    private let onPickAnother: (() -> Void)?

    init(
        items: [TeachMeItem],
        mode: TeachMeMode,
        quizTitle: String,
        userName: String,
        examDate: Date?,
        prelude: [TeachMeMessage] = [],
        onPickAnother: (() -> Void)? = nil
    ) {
        _model = StateObject(
            wrappedValue: TeachMeViewModel(
                items: items,
                mode: mode,
                quizTitle: quizTitle,
                userName: userName,
                examDate: examDate,
                prelude: prelude
            )
        )
        showIntro = prelude.isEmpty
        self.onPickAnother = onPickAnother
    }

    private struct Chip: Hashable {
        enum Kind { case next, reply, another }
        let title: String
        let kind: Kind
    }

    private let quickReplies = [
        "Explain it simpler",
        "Give me an example"
    ]

    private var chips: [Chip] {
        if model.finished {
            return onPickAnother == nil ? [] : [Chip(title: "Pick another quiz", kind: .another)]
        }
        var c = [Chip(title: model.isLastQuestion ? "Finish" : "Next question", kind: .next)]
        c += quickReplies.map { Chip(title: $0, kind: .reply) }
        return c
    }

    private var available: Bool { TeachMeAvailability.isAvailable }

    private var visibleMessages: [TeachMeMessage] {
        model.messages.filter { !$0.text.isEmpty }
    }

    private var showSpinner: Bool {
        model.isResponding && (model.messages.last?.text.isEmpty ?? true)
    }

    private var showChips: Bool {
        !model.messages.isEmpty
        && !model.isResponding
        && model.input.isEmpty
        && !chips.isEmpty
    }

    private var introText: String {
        let n = model.totalCount
        switch model.mode {
        case .missed:
            return "Let's go over the \(n) question\(n == 1 ? "" : "s") you missed."
        case .wholeQuiz:
            let name = model.quizTitle.isEmpty ? "this quiz" : model.quizTitle
            return "Let's study \(name): \(n) question\(n == 1 ? "" : "s")."
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if !available {
                Spacer()
                    Text("Your selected AI model isn't available right now. Choose another model in Settings.")
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding()
                Spacer()
            } else if model.totalCount == 0 {
                TeachMePane(userName: model.userName)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            if showIntro {
                                Text(introText)
                                    .foregroundColor(.secondary)
                                    .font(.callout)
                            }

                            ForEach(visibleMessages) { m in
                                bubble(m).id(m.id)
                            }

                            if showSpinner {
                                ProgressView().padding(.leading)
                            }

                            Color.clear.frame(height: 1).id("bottom")
                        }
                        .padding(.horizontal)
                    }
                    .onChange(of: model.messages.last?.text) { _ in
                        withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                    }
                    .onChange(of: model.messages.count) { _ in
                        withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                    }
                }

                inputBar
            }
        }
        .task { if available { await model.start() } }
        .overlay {
            if let message = model.errorMessage {
                ZStack {
                    Color.black.opacity(0.35)
                        .ignoresSafeArea()
                        .onTapGesture { model.errorMessage = nil }

                    VStack(spacing: 14) {
                        Image(systemName: "eye.trianglebadge.exclamationmark.fill")
                            .font(.system(size: 44))
                            .foregroundStyle(.orange)

                        Text("Something went wrong")
                            .font(.headline)

                        Text(message)
                            .font(.callout)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)

                        Button("OK") { model.errorMessage = nil }
                            .shoquizGlassProminentButtonStyle()
                    }
                    .padding(24)
                    .frame(maxWidth: 300)
                    .shoquizGlassEffect(.regular, in: RoundedRectangle(cornerRadius: 28), fallback: .thinMaterial)
                    .transition(.scale.combined(with: .opacity))
                }
            }
        }
        .animation(.spring(), value: model.errorMessage)
        .animation(.easeOut(duration: 0.2), value: showChips)
    }

    // MARK: Pieces

    private var inputBar: some View {
        VStack(spacing: 8) {

            if showChips {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(chips, id: \.self) { chip in
                            Button {
                                switch chip.kind {
                                case .next: Task { await model.nextQuestion() }
                                case .reply: Task { await model.send(chip.title) }
                                case .another: onPickAnother?()
                                }
                            } label: {
                                Text(chip.title)
                                    .font(.subheadline)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                            }
                            .buttonStyle(.plain)
                            .shoquizGlassEffect(.interactive, in: RoundedRectangle(cornerRadius: 16), fallback: .thinMaterial)
                        }
                    }
                    .padding(.horizontal)
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            HStack(alignment: .bottom, spacing: 10) {
                TextField("Ask something…", text: $model.input, axis: .vertical)
                    .lineLimit(1...5)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .shoquizGlassEffect(.interactive, in: RoundedRectangle(cornerRadius: 20), fallback: .thinMaterial)

                Button {
                    Task { await model.send() }
                } label: {
                    Image(systemName: "arrow.up").font(.title)
                }
                .disabled(
                    model.isResponding ||
                    model.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                )
            }
            .shoquizGlassProminentButtonStyle()
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .padding(.top, 6)
        .background(.bar)
    }

    @ViewBuilder
    private func bubble(_ m: TeachMeMessage) -> some View {
        if m.isNote {
            Text(m.text)
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
        } else {
            VStack(alignment: m.isUser ? .trailing : .leading, spacing: 8) {
                Text(LocalizedStringKey(m.text))
                    .padding(10)
                    .foregroundStyle(m.isUser ? .white : .primary)
                    .shoquizGlassEffect(
                        m.isUser ? .accentTinted : .regular,
                        in: RoundedRectangle(cornerRadius: 14),
                        fallback: m.isUser ? Color.accentColor : Color(.secondarySystemBackground)
                    )
            }
            .frame(maxWidth: .infinity, alignment: m.isUser ? .trailing : .leading)
        }
    }
}
