//
//  CarPlayQuizLibrary.swift
//  CarPlayQuizLibrary
//
//  Created by kat on 11/22/26.
//

import Foundation

@MainActor
enum CarPlayQuizLibrary {
    private static let supportedExtensions: Set<String> = [
        "shoquiz",
        "shoquizn",
        "shoquizstudent",
        "shoquizstudentn"
    ]

    static func availableQuizzes() -> [CarPlayQuiz] {
        let directory = ShoquizViewModel.docs
        let files = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []

        return files
            .filter { supportedExtensions.contains($0.pathExtension.lowercased()) }
            .compactMap { try? loadQuiz(from: $0) }
            .sorted {
                $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
            }
    }

    static func loadQuiz(from url: URL) throws -> CarPlayQuiz {
        let data = try Data(contentsOf: url)
        let root = try JSONSerialization.jsonObject(with: data)

        guard let object = root as? [String: Any],
              let questionDictionary = object["questions"] as? [String: Any]
        else {
            throw CarPlayQuizLibraryError.invalidQuiz
        }

        let entries = questionDictionary.compactMap { key, value -> RawQuestion? in
            guard let question = value as? [String: Any] else { return nil }
            return RawQuestion(key: key, payload: question, order: orderValue(question["order"]))
        }
        .sorted(by: questionOrder)

        let questions = entries.map { makeQuestion(from: $0) }
        guard !questions.isEmpty else {
            throw CarPlayQuizLibraryError.invalidQuiz
        }

        let fallbackTitle = url.deletingPathExtension().lastPathComponent
        let title = stringValues(object["title"]).first ?? fallbackTitle
        return CarPlayQuiz(url: url, title: title, questions: questions)
    }

    private static func makeQuestion(from raw: RawQuestion) -> CarPlayQuizQuestion {
        let payload = raw.payload
        let type = stringValues(payload["type"]).first?.lowercased() ?? "typed"
        let isBlank = type.contains("blank")
        let isChoice = type.contains("2choice") || type.contains("choice")
        let isOpenResponse = type.contains("explain") || type.contains("html")

        let prompt = stringValues(payload["prompts"]).first ?? raw.key
        let start = stringValues(payload["start"]).first ?? ""
        let end = stringValues(payload["end"]).first ?? ""
        let spokenPrompt: String
        if isBlank && (!start.isEmpty || !end.isEmpty) {
            spokenPrompt = String(localized: "Fill in the blank: \(start) blank \(end).")
        } else {
            spokenPrompt = prompt
        }

        let answers = stringValues(payload["answers"])
        let checkedAnswers = commaSeparatedValues(payload["checkanswers"])
        let correctAnswers: [String]
        if isOpenResponse {
            correctAnswers = []
        } else if isBlank {
            correctAnswers = stringValues(payload["blank"])
        } else if isChoice {
            correctAnswers = checkedAnswers.isEmpty ? answers : checkedAnswers
        } else {
            correctAnswers = answers.isEmpty ? checkedAnswers : answers
        }

        let wrongAnswers = commaSeparatedValues(payload["wronganswers"])
        let choices = isChoice
            ? uniqueValues(correctAnswers + wrongAnswers)
            : []
        let explanation = isOpenResponse
            ? (answers.first ?? stringValues(payload["refrence"]).first ?? "")
            : ""

        return CarPlayQuizQuestion(
            id: raw.key,
            prompt: spokenPrompt,
            type: type,
            correctAnswers: uniqueValues(correctAnswers),
            choices: choices,
            explanation: explanation
        )
    }

    private static func questionOrder(_ lhs: RawQuestion, _ rhs: RawQuestion) -> Bool {
        switch (lhs.order, rhs.order) {
        case let (left?, right?):
            if left != right { return left < right }
            return lhs.key.localizedStandardCompare(rhs.key) == .orderedAscending
        case (_?, nil):
            return true
        case (nil, _?):
            return false
        case (nil, nil):
            return lhs.key.localizedStandardCompare(rhs.key) == .orderedAscending
        }
    }

    private static func orderValue(_ value: Any?) -> Int? {
        if let number = value as? Int { return number }
        return stringValues(value).first.flatMap(Int.init)
    }

    private static func stringValues(_ value: Any?) -> [String] {
        if let string = value as? String {
            return string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? [] : [string]
        }
        if let values = value as? [Any] {
            return values.flatMap { stringValues($0) }
        }
        return []
    }

    private static func commaSeparatedValues(_ value: Any?) -> [String] {
        stringValues(value).flatMap { item in
            item.split(separator: ",").map {
                String($0).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        .filter { !$0.isEmpty }
    }

    private static func uniqueValues(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { value in
            let normalized = CarPlayQuizQuestion.normalize(value)
            return !normalized.isEmpty && seen.insert(normalized).inserted
        }
    }
}

struct CarPlayQuiz: Identifiable {
    var id: String { url.standardizedFileURL.path }
    var url: URL
    var title: String
    var questions: [CarPlayQuizQuestion]
}

struct CarPlayQuizQuestion: Identifiable {
    var id: String
    var prompt: String
    var type: String
    var correctAnswers: [String]
    var choices: [String]
    var explanation: String

    var isChoiceQuestion: Bool { type.contains("2choice") || type.contains("choice") }
    var isOpenResponseQuestion: Bool { type.contains("explain") || type.contains("html") }

    var gradingKind: VoiceQuestionKind {
        if type.contains("blank") { return .blank }
        if isChoiceQuestion { return .choice }
        if type.contains("explain") { return .explain }
        if type.contains("html") { return .html }
        return .standard
    }

    var isGradable: Bool { !correctAnswers.isEmpty || isOpenResponseQuestion }

    var gradingAnswers: [String] {
        if !correctAnswers.isEmpty { return correctAnswers }
        return explanation.isEmpty ? [] : [explanation]
    }

    var referenceAnswer: String {
        if !correctAnswers.isEmpty {
            return correctAnswers.joined(separator: ", ")
        }
        return explanation
    }

    func spokenPrompt(questionNumber: Int, totalQuestions: Int) -> String {
        let options = choices.enumerated().map { index, choice in
            String(localized: "Option \(Self.optionLabel(index)) is \(choice).")
        }
        .joined(separator: " ")

        let responseInstruction = choices.isEmpty
            ? String(localized: "Say your answer, or say repeat, skip, or stop.")
            : String(localized: "Say the answer or its option letter, or say repeat, skip, or stop.")
        let spokenOptions = options.isEmpty ? "" : " \(options)"

        return String(localized: "Question \(questionNumber) of \(totalQuestions). \(prompt)\(spokenOptions) \(responseInstruction)")
    }

    func matches(answer: String) -> Bool {
        let normalizedAnswer = Self.normalize(answer)
        guard !normalizedAnswer.isEmpty, !correctAnswers.isEmpty else { return false }

        if isChoiceQuestion {
            let selected = selectedChoiceIndices(in: normalizedAnswer)
            if !selected.isEmpty {
                let expected = Set(choices.indices.filter { index in
                    correctAnswers.contains { Self.normalize($0) == Self.normalize(choices[index]) }
                })
                if expected.count > 1 {
                    return selected == expected
                }
                return selected.contains(expected.first ?? -1)
            }
        }

        return correctAnswers.contains { correctAnswer in
            let normalizedCorrect = Self.normalize(correctAnswer)
            return normalizedAnswer == normalizedCorrect
                || (normalizedCorrect.count >= 5 && normalizedAnswer.contains(normalizedCorrect))
                || (normalizedAnswer.count >= 5 && normalizedCorrect.contains(normalizedAnswer))
        }
    }

    static func normalize(_ value: String) -> String {
        value
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .joined(separator: " ")
    }

    private func selectedChoiceIndices(in normalizedAnswer: String) -> Set<Int> {
        let words = normalizedAnswer.split(separator: " ").map(String.init)
        var selected = Set<Int>()

        let vocab = VoiceCommandVocabulary.current
        let optionWords = Set(vocab.optionWords + ["option", "choice"])

        for index in choices.indices {
            let label = Self.optionLabel(index).lowercased()
            let labelForms = optionWords.flatMap { ["\($0) \(label)", "\($0)\(label)"] }
            if normalizedAnswer == label
                || labelForms.contains(where: { normalizedAnswer.contains($0) }) {
                selected.insert(index)
                continue
            }

            if index < 4 {
                let english = [["first"], ["second"], ["third"], ["fourth"]][index]
                    + [["one", "two", "three", "four"][index]]
                let spoken = Set(vocab.ordinals[index] + [vocab.numbers[index]] + english)
                let withOption = spoken.flatMap { word in
                    optionWords.flatMap { ["\($0) \(word)", "\($0)\(word)", "number \(word)"] }
                }
                if spoken.contains(normalizedAnswer) || withOption.contains(normalizedAnswer) {
                    selected.insert(index)
                    continue
                }
            }

            if words.count <= 6 && words.contains(label) {
                selected.insert(index)
            }
        }

        return selected
    }

    private static func optionLabel(_ index: Int) -> String {
        guard let scalar = UnicodeScalar(65 + index) else { return "\(index + 1)" }
        return String(Character(scalar))
    }
}

private struct RawQuestion {
    var key: String
    var payload: [String: Any]
    var order: Int?
}

private enum CarPlayQuizLibraryError: Error {
    case invalidQuiz
}
