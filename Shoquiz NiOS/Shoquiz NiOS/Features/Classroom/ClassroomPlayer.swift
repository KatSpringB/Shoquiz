//
//  ClassroomPlayer.swift
//  ClassroomPlayer
//
//  Created by kat on 9/30/26.
//


import Foundation

struct ClassroomPlayer: Codable, Identifiable, Hashable {
    var id: String { name }
    var name: String
    var score: Int = 0
}

struct ClassroomQuestion {
    var prompt: String
    var type: String            // typed / 2choice / explain / blank / html
    var choices: [String]
    var accepted: [String]      // every answer that earns points
    var explanation: String
    var answer: String {
        type == "2choice" ? (accepted.first ?? "") : accepted.joined(separator: " / ")
    }
    var isGraded: Bool { ["typed", "2choice", "blank"].contains(type) }
}



/// What students receive (no answer inside)
struct ClassroomQuestionPublic: Codable {
    var index: Int
    var total: Int
    var prompt: String
    var type: String
    var choices: [String]
    var seconds: Int
}

struct ClassroomAnswer: Codable {
    var index: Int
    var text: String
}

enum ClassroomMessage: Codable {
    case lobby(players: [ClassroomPlayer], title: String)
    case question(ClassroomQuestionPublic)
    case reveal(correct: String, explanation: String)
    case result(correct: Bool, gained: Int, total: Int)
    case leaderboard([ClassroomPlayer])
    case finished(leaderboard: [ClassroomPlayer], title: String, quizFile: Data?)
}

struct LoadedQuiz: Identifiable {
    let id = UUID()
    var title: String
    var questions: [ClassroomQuestion]
    var raw: Data              // the original .shoquizn file, sent to students at the end
}

enum ClassroomQuiz {
    static let serviceType = "shoquiz-class"

    static func load(url: URL) throws -> LoadedQuiz {
        let raw = try Data(contentsOf: url)
        let decoded = try JSONDecoder().decode(ShoquizData.self, from: raw)
        var result: [ClassroomQuestion] = []
        for (key, q) in decoded.questions {
            result.append(makeQuestion(key: key, q: q))
        }
        return LoadedQuiz(title: url.deletingPathExtension().lastPathComponent,
                          questions: result.shuffled(), raw: raw)
    }

    private static func split(_ items: [String]?) -> [String] {
        (items ?? []).flatMap { item in
            item.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        }
    }

    private static func makeQuestion(key: String, q: Question) -> ClassroomQuestion {
        let prompt = q.prompts.first ?? key

        if q.type.contains("explain") {
            return ClassroomQuestion(prompt: prompt, type: "explain", choices: [],
                                     accepted: [], explanation: q.answers?.first ?? "")
        }
        if q.type.contains("html") {
            return ClassroomQuestion(prompt: prompt, type: "html", choices: [],
                                     accepted: [], explanation: q.refrence?.first ?? "")
        }
        if q.type.contains("blank") {
            let text = "\(q.start?.first ?? "") ▁▁▁▁▁ \(q.end?.first ?? "")"
            return ClassroomQuestion(prompt: text, type: "blank", choices: [],
                                     accepted: q.blank ?? [], explanation: "")
        }
        if q.type.contains("typed") {
            return ClassroomQuestion(prompt: prompt, type: "typed", choices: [],
                                     accepted: q.answers ?? [], explanation: "")
        }
        // multiple choice
        let correct = split(q.checkanswers)
        let options = (correct + split(q.wronganswers)).shuffled()
        return ClassroomQuestion(prompt: prompt, type: "2choice", choices: options,
                                 accepted: correct, explanation: "")
    }
}
