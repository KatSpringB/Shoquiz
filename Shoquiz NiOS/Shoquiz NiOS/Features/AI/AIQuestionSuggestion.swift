//
//  AIQuestionSuggestion.swift
//  AIQuestionSuggestion
//
//  Created by kat on 9/28/26.
//


import SwiftUI
import UIKit

// Plain type so QuizMakerView can use it without AI framework availability gates.
struct AIQuestionSuggestion: Identifiable {
    let id = UUID()
    var prompt: String
    var type: String        // "typed", "2choice", "blank"
    var answer: String
    var wrongAnswers: String
    var blankStart: String
    var blankEnd: String
}

struct GeneratedQuestion: Decodable {
    var prompt: String

    var format: String

    var answer: String

    var wrongAnswers: [String]

    var blankStart: String

    var blankEnd: String

    private enum CodingKeys: String, CodingKey {
        case prompt, format, answer, wrongAnswers, blankStart, blankEnd
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        prompt = try values.decode(String.self, forKey: .prompt)
        format = try values.decodeIfPresent(String.self, forKey: .format) ?? "typed"
        answer = try values.decodeIfPresent(String.self, forKey: .answer) ?? ""
        wrongAnswers = try values.decodeIfPresent([String].self, forKey: .wrongAnswers) ?? []
        blankStart = try values.decodeIfPresent(String.self, forKey: .blankStart) ?? ""
        blankEnd = try values.decodeIfPresent(String.self, forKey: .blankEnd) ?? ""
    }
}

struct GeneratedQuestionSet: Decodable {
    var questions: [GeneratedQuestion]
}

@available(iOS 16.0, *)
struct AIAssistantView: View {

    var scannedText: String
    var isTeacherMode: Bool = false
    var onAdd: ([AIQuestionSuggestion]) -> Void

    @Environment(\.dismiss) private var dismiss

    private enum Mode: String, CaseIterable, Identifiable {
        case questions = "Make Questions"
        case chat = "Chat"
        var id: String { rawValue }
    }

    private struct Message: Identifiable {
        let id = UUID()
        let isUser: Bool
        var text: String
        var suggestions: [AIQuestionSuggestion] = []
    }

    @State private var mode: Mode = .questions
    @State private var messages: [Message] = []
    @State private var input = ""
    @State private var count = 5
    @State private var isWorking = false
    @State private var addedIDs: Set<UUID> = []
    @State private var errorMessage: String? = nil
    @State private var presetsDismissed = false
    @State private var chatHistory: [ShoquizAIMessage] = []

    private let presetQuestions = [
        "How do I make my questions more concise?",
        "How can I make my questions harder?"
    ]

    private var available: Bool {
        ShoquizAI.isAvailable
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {

                if isTeacherMode {
                    Picker("Mode", selection: $mode) {
                        ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding()
                }

                if !available {
                    Spacer()
                    Text("Your selected AI model isn't available right now. Choose another model in Settings.")
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding()
                    Spacer()
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 12) {
                                if messages.isEmpty {
                                    Text(mode == .questions
                                         ? "Paste your notes, then tap send. I'll turn them into questions you can add to your quiz."
                                         : "Ask me anything about writing your quiz.")
                                        .foregroundColor(.secondary)
                                        .font(.callout)
                                }
                                ForEach(messages) { m in
                                    bubble(m).id(m.id)
                                }
                                if isWorking {
                                    ProgressView().padding(.leading)
                                }
                            }
                            .padding(.horizontal)
                        }
                                .onChange(of: messages.count) { _ in
                            if let last = messages.last {
                                withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                            }
                        }
                    }

                    inputBar
                }
            }
            .navigationTitle("Quiz Assistant")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if !isTeacherMode { mode = .questions }
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .overlay {
            if let message = errorMessage {
                ZStack {
                    Color.black.opacity(0.35)
                        .ignoresSafeArea()
                        .onTapGesture { errorMessage = nil }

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

                        Button("OK") { errorMessage = nil }
                            .shoquizGlassProminentButtonStyle()
                    }
                    .padding(24)
                    .frame(maxWidth: 300)
                    .shoquizGlassEffect(.regular, in: RoundedRectangle(cornerRadius: 28), fallback: .thinMaterial)
                    .transition(.scale.combined(with: .opacity))
                }
            }
        }
        .animation(.spring(), value: errorMessage)
        .animation(.easeOut(duration: 0.2), value: presetsDismissed)
        .onChange(of: input) { newValue in
            if mode == .chat, !newValue.isEmpty { presetsDismissed = true }
        }
    }

    // MARK: Pieces

    private var inputBar: some View {
        VStack(spacing: 8) {

            if mode == .chat && !presetsDismissed {
                VStack(spacing: 8) {
                    ForEach(presetQuestions, id: \.self) { q in
                        Button {
                            presetsDismissed = true
                            input = q
                            send()
                        } label: {
                            Text(q)
                                .font(.subheadline)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                        }
                        .buttonStyle(.plain)
                        .shoquizGlassEffect(.interactive, in: RoundedRectangle(cornerRadius: 16), fallback: .thinMaterial)
                    }
                }
                .padding(.horizontal)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            if mode == .questions {
                Stepper("Questions: \(count)", value: $count, in: 1...10)
                    .font(.footnote)
                    .padding(.horizontal)
            }

            HStack(alignment: .bottom, spacing: 10) {
                Button {
                    input = UIPasteboard.general.string ?? ""
                } label: {
                    Image(systemName: "doc.on.clipboard").font(.title3)
                }

                if !scannedText.isEmpty {
                    Button {
                        input = scannedText
                    } label: {
                        Image(systemName: "doc.text.viewfinder").font(.title3)
                    }
                }

                TextField(
                    mode == .questions ? "Paste notes here…" : "Ask something…",
                    text: $input,
                    axis: .vertical
                )
                .lineLimit(1...5)
                .textFieldStyle(.plain)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .shoquizGlassEffect(.interactive, in: RoundedRectangle(cornerRadius: 20), fallback: .thinMaterial)

                Button {
                    send()
                } label: {
                    Image(systemName: "arrow.up").font(.title)
                }
                .disabled(isWorking || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .shoquizGlassProminentButtonStyle()
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .padding(.top, 6)
      .background(.bar)
       // .background(
           // LinearGradient(
               // colors: [Color(.tertiarySystemFill).opacity(0), Color(.systemBackground)],
              //  startPoint: .top,
            //    endPoint: .center
          //  )
        //    .ignoresSafeArea()
      //  )
    }

    @ViewBuilder
    private func bubble(_ m: Message) -> some View {
        VStack(alignment: m.isUser ? .trailing : .leading, spacing: 8) {
            Text(m.text)
                .padding(10)
                .foregroundStyle(m.isUser ? .white : .primary)
                .shoquizGlassEffect(
                    m.isUser ? .accentTinted : .regular,
                    in: RoundedRectangle(cornerRadius: 14),
                    fallback: m.isUser ? Color.accentColor : Color(.secondarySystemBackground)
                )
                .lineLimit(m.isUser ? 6 : nil)

            if !m.suggestions.isEmpty {
                ForEach(m.suggestions) { s in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.type == "blank"
                             ? "\(s.blankStart) ____ \(s.blankEnd)"
                             : s.prompt)
                            .font(.subheadline.weight(.semibold))
                        Text("Answer: \(s.answer)").font(.caption)
                        if s.type == "2choice" {
                            Text("Wrong: \(s.wrongAnswers)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .shoquizGlassEffect(.regular, in: RoundedRectangle(cornerRadius: 10), fallback: Color(.secondarySystemBackground))
                }

                if addedIDs.contains(m.id) {
                    Label("Added to quiz", systemImage: "checkmark.circle.fill")
                        .foregroundColor(.green)
                        .font(.footnote)
                } else {
                    Button("Add \(m.suggestions.count) to quiz") {
                        onAdd(m.suggestions)
                        addedIDs.insert(m.id)
                    }
                    .shoquizGlassProminentButtonStyle()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: m.isUser ? .trailing : .leading)
    }

    // MARK: Sending

    private func send() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isWorking else { return }

        messages.append(Message(isUser: true, text: text))
        input = ""
        isWorking = true
        let currentMode = isTeacherMode ? mode : .questions
        let n = count

        Task {
            do {
                switch currentMode {

                case .chat:
                    let answer = try await ShoquizAI.complete(
                        system: "You are a helpful assistant inside a quiz maker app. Help the user write clear quiz questions and answers. Keep replies short.",
                        prompt: text,
                        history: chatHistory
                    )
                    chatHistory.append(ShoquizAIMessage(role: .user, text: text))
                    chatHistory.append(ShoquizAIMessage(role: .assistant, text: answer))
                    messages.append(Message(isUser: false, text: answer))

                case .questions:
                    let result = try await ShoquizAI.completeJSON(
                        GeneratedQuestionSet.self,
                        system: "You write quiz questions strictly from the content the user gives you. Never invent facts that aren't in the content. Keep questions and answers short and unambiguous. Return JSON with a questions array. Each question has prompt, format (typed, multiple, or blank), answer, wrongAnswers (array of strings), blankStart, and blankEnd.",
                        prompt: "Write exactly \(n) quiz questions from this content. Mix the formats.\n\n\(text)"
                    )
                    let items = result.questions.map(convert)
                    messages.append(Message(
                        isUser: false,
                        text: "Here are \(items.count) questions.",
                        suggestions: items
                    ))
                }
            } catch {
                errorMessage = friendlyError(error)
            }
            isWorking = false
        }
    }

    private func convert(_ g: GeneratedQuestion) -> AIQuestionSuggestion {
        let type: String
        switch g.format {
        case "multiple": type = "2choice"
        case "blank":    type = "blank"
        default:         type = "typed"
        }
        return AIQuestionSuggestion(
            prompt: g.prompt,
            type: type,
            answer: g.answer,
            wrongAnswers: g.wrongAnswers.joined(separator: ", "),
            blankStart: g.blankStart,
            blankEnd: g.blankEnd
        )
    }

    private func friendlyError(_ error: Error) -> String {
        return "\(error.localizedDescription)\n\nIf your text is very long, try pasting a smaller chunk."
    }
}
