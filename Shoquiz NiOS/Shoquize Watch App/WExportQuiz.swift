//
//  WExportQuiz.swift
//  WExportQuiz
//
//  Created by kat on 11/22/26.
//


import SwiftUI

// MARK: - Export models (same JSON shape as the iPhone's QuizMakerView)

private struct WExportQuiz: Codable {
    var title: String
    var questions: [String: WExportQuestion]
    var reuseanswers: Bool?
}

private struct WExportQuestion: Codable {
    var type: [String]
    var prompts: [String]
    var answers: [String]?
    var checkanswers: [String]?
    var wronganswers: [String]?
    var start: [String]?
    var blank: [String]?
    var end: [String]?
    var order: Int?
}

// MARK: - Draft types

private enum WDraftType: String, CaseIterable, Identifiable {
    case typed
    case twoChoice
    case blank

    var id: String { rawValue }

    var label: String {
        switch self {
        case .typed:     return "Typed"
        case .twoChoice: return "Multiple Choice"
        case .blank:     return "Fill in the Blank"
        }
    }
}

private struct WDraft: Identifiable {
    let id = UUID()
    let shuffleSeed = UInt64.random(in: UInt64.min...UInt64.max)

    var type: WDraftType = .typed
    var prompt = ""

    // typed
    var typedAnswer = ""

    // multiple choice
    var correctAnswer = ""

    // blank
    var blankStart = ""
    var blankAnswer = ""
    var blankEnd = ""
}

private struct WSeededRNG: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

// MARK: - Maker

struct QuizMakerWatchView: View {
    @EnvironmentObject var store: WatchStore
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var drafts: [WDraft] = []
    @State private var showSaveError = false

    private func trimmed(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        List {
            Section("Quiz Info") {
                TextField("Quiz Title", text: $title)
            }

            Section {
                if drafts.isEmpty {
                    Text("No questions yet.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                ForEach($drafts) { $draft in
                    NavigationLink {
                        WQuestionEditor(draft: $draft)
                    } label: {
                        rowLabel(for: draft)
                    }
                }
                .onDelete { drafts.remove(atOffsets: $0) }

                Button {
                    drafts.append(WDraft())
                } label: {
                    Label("Add Question", systemImage: "plus.circle.fill")
                }
                .tint(.green)
            } header: {
                Text("Questions")
            } footer: {
                Text("Wrong answers for multiple choice come from your other multiple choice questions, so you need at least 2. Swipe left to delete.")
                    .font(.caption2)
            }

            Section {
                Button("Save") { save() }
                    .disabled(!canSave)
                    .tint(.green)
            }
        }
        .navigationTitle("New Quiz")
        .alert("Couldn't Save Quiz", isPresented: $showSaveError) {
            Button("OK", role: .cancel) {}
        }
    }

    @ViewBuilder
    private func rowLabel(for d: WDraft) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(promptText(for: d, fallback: "New Question"))
                .lineLimit(2)
            Text(d.type.label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Reused wrong answers (same rules as the iPhone)

    /// Up to 3 correct answers from the other multiple choice questions.
    /// Skips duplicates, the question's own answer, and answers containing commas.
    private func reusedWrongAnswers(for draft: WDraft) -> String {
        let correct = trimmed(draft.correctAnswer)
        var seen = Set<String>([correct.lowercased()])
        var pool: [String] = []

        for q in drafts where q.type == .twoChoice && q.id != draft.id {
            let a = trimmed(q.correctAnswer)
            if a.isEmpty || a.contains(",") { continue }
            if seen.insert(a.lowercased()).inserted { pool.append(a) }
        }

        var rng = WSeededRNG(state: draft.shuffleSeed)
        return pool.shuffled(using: &rng).prefix(3).joined(separator: ", ")
    }

    // MARK: - Validation

    private var canSave: Bool {
        if trimmed(title).isEmpty { return false }
        if drafts.isEmpty { return false }

        for q in drafts {
            switch q.type {
            case .blank:
                if trimmed(q.blankStart).isEmpty { return false }
                if trimmed(q.blankAnswer).isEmpty { return false }
            case .typed:
                if trimmed(q.prompt).isEmpty { return false }
                if trimmed(q.typedAnswer).isEmpty { return false }
            case .twoChoice:
                if trimmed(q.prompt).isEmpty { return false }
                if trimmed(q.correctAnswer).isEmpty { return false }
                if reusedWrongAnswers(for: q).isEmpty { return false }
            }
        }
        return true
    }

    // MARK: - Export

    private func promptText(for d: WDraft, fallback: String = "Question") -> String {
        let source: String
        if d.type == .blank {
            source = "\(trimmed(d.blankStart)) ____ \(trimmed(d.blankEnd))"
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed(d.blankStart).isEmpty && trimmed(d.blankEnd).isEmpty { return fallback }
        } else {
            source = trimmed(d.prompt)
        }
        return source.isEmpty ? fallback : source
    }

    private func exportQuestion(from d: WDraft, order: Int) -> WExportQuestion {
        let prompt = promptText(for: d)

        switch d.type {
        case .typed:
            return WExportQuestion(type: ["typed"], prompts: [prompt],
                                   answers: [trimmed(d.typedAnswer)],
                                   order: order)
        case .twoChoice:
            return WExportQuestion(type: ["2choice"], prompts: [prompt],
                                   checkanswers: [trimmed(d.correctAnswer)],
                                   wronganswers: [reusedWrongAnswers(for: d)],
                                   order: order)
        case .blank:
            return WExportQuestion(type: ["blank"], prompts: [], answers: [],
                                   checkanswers: [], wronganswers: [],
                                   start: [trimmed(d.blankStart)],
                                   blank: [trimmed(d.blankAnswer)],
                                   end: [trimmed(d.blankEnd)],
                                   order: order)
        }
    }

    private func save() {
        guard canSave else { return }

        var dict: [String: WExportQuestion] = [:]
        for (i, d) in drafts.enumerated() {
            let prompt = promptText(for: d)
            var key = prompt
            var suffix = 2
            while dict[key] != nil {
                key = "\(prompt) (\(suffix))"
                suffix += 1
            }
            dict[key] = exportQuestion(from: d, order: i)
        }

        // Watch-made quizzes always reuse other answers as wrong answers.
        let quiz = WExportQuiz(title: trimmed(title), questions: dict, reuseanswers: true)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]

        guard let data = try? encoder.encode(quiz),
              store.saveQuiz(data: data, title: trimmed(title)) else {
            showSaveError = true
            return
        }

        dismiss()
    }
}

// MARK: - Question editor

private struct WQuestionEditor: View {
    @Binding var draft: WDraft

    var body: some View {
        List {
            Picker("Type", selection: $draft.type) {
                ForEach(WDraftType.allCases) { type in
                    Text(type.label).tag(type)
                }
            }

            switch draft.type {

            case .typed:
                TextField("Question prompt", text: $draft.prompt)
                TextField("Correct answer", text: $draft.typedAnswer)

            case .twoChoice:
                TextField("Question prompt", text: $draft.prompt)
                TextField("Correct answer", text: $draft.correctAnswer)
                Text("Wrong answers will come from your other multiple choice questions.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

            case .blank:
                TextField("Text before the blank", text: $draft.blankStart)
                TextField("Correct answer for the blank", text: $draft.blankAnswer)
                TextField("Text after the blank (optional)", text: $draft.blankEnd)
                Text("Example: \"Benjamin Franklin is not\" ____ \".\" with the answer \"a turkey\"")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Question")
    }
}
