//
//  QuickActionType.swift
//  QuickActionType
//
//  Created by kat on 9/4/26.
//


import UIKit

enum QuickActionType: String {
    case maker = "ido.Shoquiz-NiOS.maker"
    case planner = "ido.Shoquiz-NiOS.planner"
    case openQuiz = "ido.Shoquiz-NiOS.openQuiz"
}

extension Notification.Name {
    static let shoquizSwitchTab = Notification.Name("shoquizSwitchTab")
}

final class QuickActionManager {
    static let shared = QuickActionManager()
    var pendingShortcutItem: UIApplicationShortcutItem?

    private init() {}

    func handle(shortcutItem: UIApplicationShortcutItem) {
        guard let type = QuickActionType(rawValue: shortcutItem.type) else { return }

        switch type {
        case .maker:
            NotificationCenter.default.post(name: .shoquizSwitchTab, object: nil, userInfo: ["tab": "maker"])
        case .planner:
            NotificationCenter.default.post(name: .shoquizSwitchTab, object: nil, userInfo: ["tab": "planner"])
        case .openQuiz:
            if let fileName = shortcutItem.userInfo?["fileName"] as? String {
                // Reuses your existing open-quiz flow from onOpenURL
                NotificationCenter.default.post(name: .shoquizOpenFile, object: nil, userInfo: ["fileName": fileName])
            }
        }
    }

    /// Call this once at launch, and re-call it any time your recent quiz list changes
    /// (e.g. right after a quiz is opened or created).
    func updateDynamicShortcuts() {
        let maker = UIApplicationShortcutItem(
            type: QuickActionType.maker.rawValue,
            localizedTitle: "Maker",
            localizedSubtitle: nil,
            icon: UIApplicationShortcutIcon(systemImageName: "hammer.fill")
        )
        let planner = UIApplicationShortcutItem(
            type: QuickActionType.planner.rawValue,
            localizedTitle: "Planner",
            localizedSubtitle: nil,
            icon: UIApplicationShortcutIcon(systemImageName: "calendar")
        )

        let quizIconName: String
        if #available(iOS 18.0, *) {
            quizIconName = "questionmark.text.page"
        } else {
            quizIconName = "questionmark.square.fill"
        }

        let recentItems = RecentQuizzesStore.shared.recentQuizzes.prefix(2).map { quiz in
            UIApplicationShortcutItem(
                type: QuickActionType.openQuiz.rawValue,
                localizedTitle: quiz.title,
                localizedSubtitle: "Open quiz",
                icon: UIApplicationShortcutIcon(systemImageName: quizIconName),
                userInfo: ["fileName": quiz.fileName as NSSecureCoding]
            )
        }

        UIApplication.shared.shortcutItems = [maker, planner] + recentItems
    }

    /// Call in ContentView's .onAppear to fire any action that cold-launched the app
    func firePendingActionIfNeeded() {
        guard let item = pendingShortcutItem else { return }
        pendingShortcutItem = nil
        handle(shortcutItem: item)
    }
}
