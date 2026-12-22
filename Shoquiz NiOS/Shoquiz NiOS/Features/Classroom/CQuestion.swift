//
//  CQuestion.swift
//  CQuestion
//
//  Created by kat on 9/28/26.
//


import Foundation

// MARK: - Neutral quiz model every format converts through

struct CQuestion: Codable, Identifiable, Hashable {
    var id = UUID()
    var text: String
    var answers: [String]
    var correct: [Int]          // indices into answers
    var timeLimit: Int = 20     // seconds, 0 = untimed
    var explanation: String = ""
    enum CodingKeys: String, CodingKey { case text, answers, correct, timeLimit, explanation }
}

struct CQuiz: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var questions: [CQuestion]
    enum CodingKeys: String, CodingKey { case title, questions }
}

enum ConvFormat: String, CaseIterable, Identifiable {
    case shoquiz, kahoot, blooket, anki
    var id: String { rawValue }

    var title: String {
        switch self {
        case .shoquiz: return "Shoquizn"
        case .kahoot: return "Kahoot"
        case .blooket: return "Blooket"
        case .anki: return "Anki (.apkg)"
        }
    }
    var ext: String {
        switch self {
        case .shoquiz: return "shoquizn"
        case .kahoot: return "xlsx"
        case .blooket: return "csv"
        case .anki: return "apkg"
        }
    }
    var icon: String {
        switch self {
        case .shoquiz: return "graduationcap"
        case .kahoot: return "k.square"
        case .blooket: return "b.square"
        case .anki: return "rectangle.stack"
        }
    }
    var howTo: String {
        switch self {
        case .shoquiz: return "A .shoquiz file you can open in Shoquiz or share with other teachers."
        case .kahoot: return "Upload the .xlsx with Kahoot's spreadsheet import when creating a kahoot."
        case .blooket: return "Use Blooket's import-from-spreadsheet option when creating a set."
        case .anki: return "Open the .apkg in Anki or AnkiMobile to import it as a deck."
        }
    }
}

struct ConvOptions: Equatable {
    var defaultTime = 20
    var shuffleAnswers = false
    var flashcardsToChoice = true
}

struct ConvError: LocalizedError {
    let message: String
    init(_ m: String) { message = m }
    var errorDescription: String? { message }
}

// MARK: - String helpers

extension String {
    var strippedHTML: String {
        var s = self
        s = s.replacingOccurrences(of: "<br\\s*/?>|</div>|</p>", with: "\n", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        for (k, v) in [("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&amp;", "&")] {
            s = s.replacingOccurrences(of: k, with: v)
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    var htmlEscaped: String {
        replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
    func clipped(_ n: Int) -> String { count > n ? String(prefix(n - 1)) + "…" : self }
}
