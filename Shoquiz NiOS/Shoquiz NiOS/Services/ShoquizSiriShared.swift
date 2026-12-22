//
//  ShoquizSiriShared.swift
//  ShoquizSiriShared
//
//  Created by kat on 9/4/26.
//

import Foundation

// MARK: - Shared Quiz Models

enum CustomQuestionResponseMode: String, Codable, CaseIterable, Identifiable {
    case typed
    case choices
    case positioning

    var id: String { rawValue }

    var title: String {
        switch self {
        case .typed: return "Typed answer"
        case .choices: return "Multiple choice"
        case .positioning: return "Place items"
        }
    }

    var questionTypeCode: String {
        switch self {
        case .typed: return "typed"
        case .choices: return "2choice"
        case .positioning: return "position"
        }
    }
}

enum CustomQuestionMatchingRule: String, Codable, CaseIterable, Identifiable {
    case exact
    case wordMatch
    case shoquizAI

    var id: String { rawValue }

    var title: String {
        switch self {
        case .exact: return "Exact answer"
        case .wordMatch: return "Match all answer words"
        case .shoquizAI: return "ShoquizAI decides"
        }
    }
}

enum CustomQuestionLayoutRegion: String, Codable, CaseIterable, Identifiable {
    case top
    case leading
    case center
    case trailing
    case bottom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .top: return "Top"
        case .leading: return "Left"
        case .center: return "Center"
        case .trailing: return "Right"
        case .bottom: return "Bottom"
        }
    }
}

enum CustomQuestionLayoutItem: String, Codable, CaseIterable, Identifiable {
    case prompt
    case instructions
    case media
    case answer
    case choices
    case movableItems
    case targetPositions

    var id: String { rawValue }

    var title: String {
        switch self {
        case .prompt: return "Question prompt"
        case .instructions: return "Instructions"
        case .media: return "Question media"
        case .answer: return "Answer field"
        case .choices: return "Choice buttons"
        case .movableItems: return "Items to move"
        case .targetPositions: return "Target positions"
        }
    }

    var symbol: String {
        switch self {
        case .prompt: return "text.bubble"
        case .instructions: return "text.alignleft"
        case .media: return "photo"
        case .answer: return "character.textbox"
        case .choices: return "list.bullet"
        case .movableItems: return "arrow.up.arrow.down"
        case .targetPositions: return "mappin.and.ellipse"
        }
    }
}

struct CustomQuestionLayoutElement: Codable, Identifiable, Equatable {
    var id: String
    var kind: CustomQuestionLayoutItem
    var region: CustomQuestionLayoutRegion

    init(id: String = UUID().uuidString,
         kind: CustomQuestionLayoutItem,
         region: CustomQuestionLayoutRegion) {
        self.id = id
        self.kind = kind
        self.region = region
    }
}

struct QuestionPlacement: Codable, Identifiable, Equatable {
    var id: String
    var item: String
    var target: String

    init(id: String = UUID().uuidString, item: String, target: String) {
        self.id = id
        self.item = item
        self.target = target
    }
}

struct CustomQuestionTargetPosition: Codable, Identifiable, Equatable {
    var id: String
    var name: String

    init(id: String = UUID().uuidString, name: String) {
        self.id = id
        self.name = name
    }
}

struct CustomQuestionFormat: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var responseMode: CustomQuestionResponseMode
    var matchingRule: CustomQuestionMatchingRule
    var caseSensitive: Bool
    var instructions: String
    var layout: [CustomQuestionLayoutElement]
    var targetPositions: [CustomQuestionTargetPosition]

    init(id: String = UUID().uuidString,
         name: String = "New Format",
         responseMode: CustomQuestionResponseMode = .typed,
         matchingRule: CustomQuestionMatchingRule = .exact,
         caseSensitive: Bool = false,
         instructions: String = "",
         layout: [CustomQuestionLayoutElement]? = nil,
         targetPositions: [CustomQuestionTargetPosition] = [
            CustomQuestionTargetPosition(name: "Left"),
            CustomQuestionTargetPosition(name: "Center"),
            CustomQuestionTargetPosition(name: "Right")
         ]) {
        self.id = id
        self.name = name
        self.responseMode = responseMode
        self.matchingRule = matchingRule
        self.caseSensitive = caseSensitive
        self.instructions = instructions
        self.layout = layout ?? Self.defaultLayout(for: responseMode)
        self.targetPositions = targetPositions
    }

    static func defaultLayout(for mode: CustomQuestionResponseMode) -> [CustomQuestionLayoutElement] {
        var elements = [
            CustomQuestionLayoutElement(kind: .prompt, region: .top),
            CustomQuestionLayoutElement(kind: .media, region: .top)
        ]

        switch mode {
        case .typed:
            elements.append(CustomQuestionLayoutElement(kind: .answer, region: .center))
        case .choices:
            elements.append(CustomQuestionLayoutElement(kind: .choices, region: .center))
        case .positioning:
            elements.append(CustomQuestionLayoutElement(kind: .movableItems, region: .center))
            elements.append(CustomQuestionLayoutElement(kind: .targetPositions, region: .bottom))
        }
        return elements
    }

    mutating func setResponseMode(_ mode: CustomQuestionResponseMode) {
        responseMode = mode
        if mode != .typed {
            matchingRule = .exact
            caseSensitive = false
        }

        let responseItems: Set<CustomQuestionLayoutItem> = [.answer, .choices, .movableItems, .targetPositions]
        layout.removeAll { responseItems.contains($0.kind) }
        let responseLayout = Self.defaultLayout(for: mode).filter { responseItems.contains($0.kind) }
        layout.append(contentsOf: responseLayout)
    }

    func matchesText(_ studentAnswer: String, acceptedAnswers: [String]) -> Bool {
        let answer = studentAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !answer.isEmpty else { return false }

        switch matchingRule {
        case .exact:
            return acceptedAnswers.contains { accepted in
                let expected = accepted.trimmingCharacters(in: .whitespacesAndNewlines)
                return caseSensitive ? answer == expected : answer.lowercased() == expected.lowercased()
            }
        case .wordMatch:
            let submittedWords = Set(Self.words(in: answer, caseSensitive: caseSensitive))
            return acceptedAnswers.contains { accepted in
                let expectedWords = Self.words(in: accepted, caseSensitive: caseSensitive)
                return !expectedWords.isEmpty && expectedWords.allSatisfy(submittedWords.contains)
            }
        case .shoquizAI:
            return false
        }
    }

    private static func words(in value: String, caseSensitive: Bool) -> [String] {
        let normalized = caseSensitive ? value : value.lowercased()
        return normalized
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }
}

struct ShoquizData: Codable {
    var questions: [String: Question]
    var customQuestionFormats: [CustomQuestionFormat]? = nil
    var questionFormatIndex: String? = nil
    var questionFormatIndexURL: String? = nil
    var customQuestionFormatFiles: [String: String]? = nil
}

struct Question: Codable {
    var type: [String]
    var prompts: [String]
    var bun: [String]?
    var answers: [String]?
    var checkanswers: [String]?
    var wronganswers: [String]?
    var start: [String]?
    var blank: [String]?
    var end: [String]?
    var refrence: [String]?
 //   var media: [String]?
    var media: QuestionMedia? = nil
    var group: String?
    var order: Int?
    var customFormatID: String? = nil
    var customPlacements: [QuestionPlacement]? = nil
}

// MARK: - Siri Quiz Loader

@available(iOS 27.0, *)
enum ShoquizSiriShared {

    // MARK: Documents Directory

    static func documentsDirectory() -> URL {
        FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        )[0]
    }

    // MARK: Find Quiz Files

    static func quizFiles() -> [URL] {
        let directory = documentsDirectory()

        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        ) else {
            return []
        }

        let supportedExtensions: Set<String> = [
            "shoquiz",
            "shoquizn",
            "shoquizstudent",
            "shoquizstudentn",
            "shobun",
            "shoquizbundle",
            "apkg"
        ]

        return files.filter {
            supportedExtensions.contains(
                $0.pathExtension.lowercased()
            )
        }
        .sorted {
            $0.lastPathComponent.localizedCaseInsensitiveCompare(
                $1.lastPathComponent
            ) == .orderedAscending
        }
    }

    // MARK: Find Quiz by Name

    static func findQuiz(named name: String) -> URL? {
        let normalizedName = normalizeName(name)

        return quizFiles().first { url in
            let fileName = url.deletingPathExtension().lastPathComponent

            return normalizeName(fileName) == normalizedName
        }
    }

    // MARK: Load Quiz

    static func loadQuiz(from url: URL) throws -> ShoquizData {
        let ext = url.pathExtension.lowercased()

        switch ext {
        case "shoquiz",
             "shoquizn",
             "shoquizstudent",
             "shoquizstudentn":

            let data = try Data(contentsOf: url)

            return try JSONDecoder().decode(
                ShoquizData.self,
                from: data
            )

        default:
            throw ShoquizSharedError.unsupportedFormat(
                url.pathExtension
            )
        }
    }

    // MARK: Normalize Names

    static func normalizeName(_ name: String) -> String {
        name
            .trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            .replacingOccurrences(
                of: "_",
                with: " "
            )
            .replacingOccurrences(
                of: "-",
                with: " "
            )
            .lowercased()
    }

    // MARK: Question Text

    static func questionText(
        for question: Question,
        fallback: String
    ) -> String {
        question.prompts.first?
            .trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            .isEmpty == false
            ? question.prompts.first!
            : fallback
    }

    // MARK: Correct Answers

    static func correctAnswers(
        for question: Question
    ) -> [String] {

        if let answers = question.answers,
           !answers.isEmpty {
            return answers
        }

        if let checkanswers = question.checkanswers,
           !checkanswers.isEmpty {
            return checkanswers
                .flatMap { value in
                    value
                        .split(separator: ",")
                        .map {
                            String($0)
                                .trimmingCharacters(
                                    in: .whitespacesAndNewlines
                                )
                        }
                }
        }

        return []
    }

    // MARK: Answer Checking

    static func isCorrect(
        answer: String,
        for question: Question
    ) -> Bool {

        let normalizedAnswer = normalizeAnswer(answer)

        let correctAnswers = correctAnswers(
            for: question
        )

        return correctAnswers.contains {
            normalizeAnswer($0) == normalizedAnswer
        }
    }

    // MARK: Answer Normalization

    static func normalizeAnswer(_ answer: String) -> String {
        answer
            .trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            .lowercased()
    }

    // MARK: Multiple Choice

    static func choices(
        for question: Question
    ) -> [String] {

        var choices: [String] = []

        if let answers = question.answers {
            choices.append(contentsOf: answers)
        }

        if let wrongAnswers = question.wronganswers {
            choices.append(contentsOf: wrongAnswers)
        }

        return choices
            .map {
                $0.trimmingCharacters(
                    in: .whitespacesAndNewlines
                )
            }
            .filter {
                !$0.isEmpty
            }
    }
}

// MARK: - Errors

@available(iOS 27.0, *)
enum ShoquizSharedError: LocalizedError {

    case unsupportedFormat(String)
    case invalidQuiz
    case quizNotFound

    var errorDescription: String? {
        switch self {

        case .unsupportedFormat(let format):
            return "Shoquiz format '\(format)' is not supported by Siri yet."

        case .invalidQuiz:
            return "The Shoquiz file is invalid."

        case .quizNotFound:
            return "The requested quiz could not be found."
        }
    }
}
