//
//  SharedWatchQuiz.swift
//  SharedWatchQuiz
//
//  Created by kat on 11/22/26.
//


import Foundation

struct SharedWatchQuiz: Codable, Identifiable, Hashable {
    var id: String          // quiz file name
    var title: String
    var colorIndex: Int
    var symbolIndex: Int
}

enum WatchWidgetShared {
    static let appGroup = "group.ido.Shoquiz-NiOS"
    static let widgetKind = "ShoquizQuizComplication"
    private static let key = "watchQuizIndex"

    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: appGroup)
    }

    static func save(_ quizzes: [SharedWatchQuiz]) {
        guard let data = try? JSONEncoder().encode(quizzes) else { return }
        defaults?.set(data, forKey: key)
    }

    static func load() -> [SharedWatchQuiz] {
        guard let data = defaults?.data(forKey: key),
              let quizzes = try? JSONDecoder().decode([SharedWatchQuiz].self, from: data)
        else { return [] }
        return quizzes
    }

    /// Deep link the complication opens (widgetURL needs no registered scheme).
    static func openURL(for quiz: SharedWatchQuiz) -> URL? {
        var components = URLComponents()
        components.scheme = "shoquizwatch"
        components.host = "quiz"
        components.queryItems = [URLQueryItem(name: "file", value: quiz.id)]
        return components.url
    }
}