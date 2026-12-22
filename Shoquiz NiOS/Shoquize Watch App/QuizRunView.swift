//
//  QuizRunView.swift
//  QuizRunView
//
//  Created by kat on 11/22/26.
//


import SwiftUI

struct QuizRunView: View {
    let item: WatchQuizItem

    private struct Feedback { let correct: Bool; let answer: String }

    @State private var questions: [WatchQuestion] = []
    @State private var index = 0
    @State private var score = 0
    @State private var typed = ""
    @State private var options: [String] = []
    @State private var feedback: Feedback?
    @State private var loaded = false

    var body: some View {
        ScrollView {
            if !loaded {
                ProgressView()
            } else if questions.isEmpty {
                Text("This quiz has no questions the watch can show.")
                    .font(.caption)
                    .multilineTextAlignment(.center)
            } else if index >= questions.count {
                finished
            } else if let feedback {
                feedbackView(feedback)
            } else {
                questionView(questions[index])
            }
        }
        .navigationTitle("\(min(index + 1, max(questions.count, 1)))/\(questions.count)")
        .onAppear {
            guard !loaded else { return }
            questions = WatchQuizLoader.load(item.url).shuffled()
            loaded = true
            prepareOptions()
        }
    }

    @ViewBuilder
    private func questionView(_ q: WatchQuestion) -> some View {
        VStack(spacing: 10) {
            Text(q.prompt)
                .font(.headline)
                .multilineTextAlignment(.center)

            switch q.kind {
            case .choice(let correct, _):
                ForEach(options, id: \.self) { option in
                    Button(option) {
                        let ok = correct.contains(option)
                        record(ok, answer: correct.joined(separator: ", "))
                    }
                }
            case .text(let correct):
                TextField("Answer", text: $typed)
                    .onSubmit { checkTyped(correct) }
                Button("Check") { checkTyped(correct) }
                    .disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    private func feedbackView(_ f: Feedback) -> some View {
        VStack(spacing: 8) {
            Image(systemName: f.correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.largeTitle)
                .foregroundStyle(f.correct ? .green : .red)
            if !f.correct {
                Text("Answer: \(f.answer)")
                    .font(.caption)
                    .multilineTextAlignment(.center)
            }
            Button("Next") {
                feedback = nil
                index += 1
                typed = ""
                prepareOptions()
            }
        }
    }

    private var finished: some View {
        VStack(spacing: 8) {
            Text("Done!").font(.title3.bold())
            Text("\(score) / \(questions.count)")
                .font(.system(size: 34, weight: .bold, design: .rounded))
            Button("Retry") {
                questions.shuffle()
                index = 0
                score = 0
                prepareOptions()
            }
        }
    }

    /// Max of 4 options: the correct answer plus up to 3 wrong ones,
    /// picked randomly from the wrong-answer pool each time a question is shown.
    private func prepareOptions() {
        guard index < questions.count else { return }
        if case .choice(let correct, let wrongPool) = questions[index].kind {
            let wrongSlots = max(0, 4 - correct.count)
            options = (correct + Array(wrongPool.shuffled().prefix(wrongSlots))).shuffled()
        }
    }

    private func checkTyped(_ correct: [String]) {
        let given = typed.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !given.isEmpty else { return }
        let ok = correct.contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == given }
        record(ok, answer: correct.joined(separator: ", "))
    }

    private func record(_ ok: Bool, answer: String) {
        if ok { score += 1 }
        feedback = Feedback(correct: ok, answer: answer)
    }
}
