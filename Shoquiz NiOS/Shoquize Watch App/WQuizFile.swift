//
//  WQuizFile.swift
//  WQuizFile
//
//  Created by kat on 11/22/26.
//


import Foundation

// Lightweight decoding of the Shoquiz JSON; unknown keys are ignored.
private struct WQuizFile: Decodable {
    var questions: [String: WQuestion]
    var reuseanswers: Bool?
}

private struct WQuestion: Decodable {
    var type: [String]
    var prompts: [String]?
    var answers: [String]?
    var checkanswers: [String]?
    var wronganswers: [String]?
    var blank: [String]?
    var start: [String]?
    var end: [String]?
}

struct WatchQuestion: Identifiable {
    enum Kind {
        case choice(correct: [String], wrongPool: [String])
        case text(correct: [String])
    }
    let id: String
    let prompt: String
    let kind: Kind
}

enum WatchQuizLoader {

    private static func clean(_ items: [String]?) -> [String] {
        (items ?? []).flatMap { $0.split(separator: ",") }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    static func load(_ url: URL) -> [WatchQuestion] {
        guard let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(WQuizFile.self, from: data)
        else { return [] }

        let reuse = file.reuseanswers ?? false
        let all = file.questions

        return all.sorted { $0.key < $1.key }.compactMap { key, q in
            // These need on-device AI / a code editor, so skip them on the watch
            if q.type.contains("explain") || q.type.contains("html") { return nil }

            if q.type.contains("typed") {
                let correct = (q.answers ?? []).filter { !$0.isEmpty }
                guard !correct.isEmpty else { return nil }
                return WatchQuestion(id: key, prompt: q.prompts?.first ?? key, kind: .text(correct: correct))
            }

            if q.type.contains("blank") {
                let correct = (q.blank ?? []).filter { !$0.isEmpty }
                guard !correct.isEmpty else { return nil }
                let prompt = (q.start?.first ?? "") + " ____ " + (q.end?.first ?? "")
                return WatchQuestion(id: key, prompt: prompt, kind: .text(correct: correct))
            }

            let correct = clean(q.checkanswers)
            guard !correct.isEmpty else { return nil }

            var wrongPool = clean(q.wronganswers)
            if reuse {
                var seen = Set(correct.map { $0.lowercased() })
                var pool: [String] = []
                for (otherKey, other) in all where otherKey != key && other.type.contains("2choice") {
                    for a in clean(other.checkanswers) where seen.insert(a.lowercased()).inserted {
                        pool.append(a)
                    }
                }
                if !pool.isEmpty { wrongPool = pool }
            }

            return WatchQuestion(
                id: key,
                prompt: q.prompts?.first ?? key,
                kind: .choice(correct: correct, wrongPool: wrongPool)
            )
        }
    }
}
