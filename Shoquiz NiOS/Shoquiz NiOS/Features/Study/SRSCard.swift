//
//  SRSCard.swift
//  SRSCard
//
//  Created by kat on 11/15/26.
//


//
//  SpacedRepetition.swift
//  Shoquiz NiOS
//

import Foundation
import Combine

struct SRSCard: Codable {
    var ease: Double = 2.5
    var interval: Int = 0      // days
    var reps: Int = 0
    var lapses: Int = 0
    var due: Date = .distantPast
}

struct SRSDeck: Codable {
    var enabled = false
    var examDate: Date? = nil
    var allKeys: [String] = []
    var cards: [String: SRSCard] = [:]
    var newPerDay = 20
    var newDay: Date? = nil
    var newToday = 0
    var totalAnswered: Int? = nil
    var totalCorrect: Int? = nil
}

enum SRSScheduler {
    /// correct -> "Good", wrong -> "Again"
    static func review(_ card: SRSCard,
                       correct: Bool,
                       examDate: Date?,
                       now: Date = Date()) -> SRSCard {
        var c = card
        let cal = Calendar.current
        let tomorrow = cal.startOfDay(
            for: cal.date(byAdding: .day, value: 1, to: now)!
        )

        if correct {
            c.reps += 1
            switch c.reps {
            case 1: c.interval = 1
            case 2: c.interval = 3
            default:
                c.interval = max(
                    c.interval + 1,
                    Int((Double(c.interval) * c.ease).rounded())
                )
            }
        } else {
            c.lapses += 1
            c.reps = 0
            c.interval = 1
            c.ease = max(1.3, c.ease - 0.2)   // only wrong answers lower ease
        }

        var due = cal.startOfDay(
            for: cal.date(byAdding: .day, value: c.interval, to: now)!
        )

        // Last review lands the day before the exam
        if let exam = examDate {
            let lastDay = cal.date(
                byAdding: .day, value: -1,
                to: cal.startOfDay(for: exam)
            )!
            due = min(due, lastDay)
        }

        c.due = max(due, tomorrow)   // never due again later today
        return c
    }
}

struct SRSStats {
    var total: Int
    var new: Int
    var learning: Int
    var mastered: Int
    var dueNow: Int
    var accuracy: Double?

    var masteredPercent: Int {
        total > 0 ? Int((Double(mastered) / Double(total) * 100).rounded()) : 0
    }
}
final class SRSStore: ObservableObject {
    static let shared = SRSStore()

    @Published private(set) var decks: [String: SRSDeck] = [:]

    private let fileURL: URL = {
        let dir = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )[0]
        try? FileManager.default.createDirectory(
            at: dir, withIntermediateDirectories: true
        )
        return dir.appendingPathComponent("spaced-repetition.json")
    }()

    private init() {
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode(
                [String: SRSDeck].self, from: data
           ) {
            decks = decoded
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(decks) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    // MARK: Settings

    func isEnabled(_ deck: String) -> Bool {
        decks[deck]?.enabled ?? false
    }

    func setEnabled(_ deck: String, _ on: Bool, examDate: Date?) {
        var d = decks[deck] ?? SRSDeck()
        d.enabled = on
        d.examDate = examDate
        decks[deck] = d
        save()
    }

    func setExamDate(_ deck: String, _ date: Date?) {
        guard var d = decks[deck], d.examDate != date else { return }
        d.examDate = date
        decks[deck] = d
        save()
    }

    func noteKeys(deck: String, keys: [String]) {
        guard var d = decks[deck] else { return }
        let sorted = keys.sorted()
        guard d.allKeys != sorted else { return }
        d.allKeys = sorted
        decks[deck] = d
        save()
    }

    func newPerDay(_ deck: String) -> Int {
        decks[deck]?.newPerDay ?? 20
    }

    func setNewPerDay(_ deck: String, _ n: Int) {
        guard var d = decks[deck] else { return }
        d.newPerDay = n
        decks[deck] = d
        save()
    }

    // MARK: Due cards (reviews first, then capped new cards)

    func dueKeys(deck: String, now: Date = Date()) -> [String] {
        guard let d = decks[deck], d.enabled else { return [] }
        let cal = Calendar.current

        if let exam = d.examDate {
            let examEnd = cal.date(
                byAdding: .day, value: 1,
                to: cal.startOfDay(for: exam)
            )!
            if now >= examEnd { return [] }
        }

        let known = Set(d.allKeys)
        let reviews = d.cards
            .filter { $0.value.due <= now && (known.isEmpty || known.contains($0.key)) }
            .map(\.key)
            .sorted()

        let usedToday = (d.newDay == cal.startOfDay(for: now)) ? d.newToday : 0
        let newKeys = d.allKeys
            .filter { d.cards[$0] == nil }
            .prefix(max(0, d.newPerDay - usedToday))

        return reviews + Array(newKeys)
    }

    func disable(_ deck: String) {
        guard var d = decks[deck] else { return }
        d.enabled = false          // keeps card progress
        decks[deck] = d
        save()
    }

    func stats(deck: String, now: Date = Date()) -> SRSStats? {
        guard let d = decks[deck], d.enabled else { return nil }
        let known = Set(d.allKeys)
        let seen = d.cards.filter { known.isEmpty || known.contains($0.key) }
        let total = known.isEmpty ? seen.count : known.count
        let mastered = seen.values.filter { $0.interval >= 21 }.count

        var acc: Double? = nil
        if let t = d.totalAnswered, t > 0 {
            acc = Double(d.totalCorrect ?? 0) / Double(t)
        }

        return SRSStats(
            total: total,
            new: max(0, total - seen.count),
            learning: seen.count - mastered,
            mastered: mastered,
            dueNow: dueKeys(deck: deck, now: now).count,
            accuracy: acc
        )
    }
    
    // MARK: Recording results

    /// outcomes: question key -> answered correctly first try
    func record(deck: String, outcomes: [String: Bool], now: Date = Date()) {
        guard var d = decks[deck], d.enabled else { return }
        let today = Calendar.current.startOfDay(for: now)

        for (key, ok) in outcomes {
            d.totalAnswered = (d.totalAnswered ?? 0) + 1
            if ok { d.totalCorrect = (d.totalCorrect ?? 0) + 1 }

            if let card = d.cards[key] {
                if card.due > now && ok { continue }   // early + correct: leave schedule alone
                d.cards[key] = SRSScheduler.review(
                    card, correct: ok, examDate: d.examDate, now: now
                )
            } else {
                d.cards[key] = SRSScheduler.review(
                    SRSCard(), correct: ok, examDate: d.examDate, now: now
                )
                if d.newDay == today {
                    d.newToday += 1
                } else {
                    d.newDay = today
                    d.newToday = 1
                }
            }
        }
        decks[deck] = d
        save()
    }
}
