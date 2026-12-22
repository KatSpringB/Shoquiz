//
//  RecentQuiz.swift
//  RecentQuiz
//
//  Created by kat on 9/4/26.
//

import Foundation

struct RecentQuiz: Codable {
    let title: String
    let fileName: String
}

final class RecentQuizzesStore {
    static let shared = RecentQuizzesStore()
    private let key = "recentQuizzes"

    var recentQuizzes: [RecentQuiz] {
        get {
            guard let data = UserDefaults.standard.data(forKey: key),
                  let quizzes = try? JSONDecoder().decode([RecentQuiz].self, from: data) else { return [] }
            return quizzes
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: key)
            }
        }
    }

    /// Call this wherever you already open/create a quiz
    func markOpened(title: String, fileName: String) {
        var current = recentQuizzes.filter { $0.fileName != fileName }
        current.insert(RecentQuiz(title: title, fileName: fileName), at: 0)
        recentQuizzes = Array(current.prefix(5)) // keep a small buffer
        QuickActionManager.shared.updateDynamicShortcuts()
    }
}
