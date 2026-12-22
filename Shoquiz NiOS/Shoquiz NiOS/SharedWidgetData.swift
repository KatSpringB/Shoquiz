//
//  SharedWidgetData.swift
//  SharedWidgetData
//
//  Created by kat on 8/19/26.
//

import Foundation

struct SharedQuizInfo: Codable, Identifiable, Hashable {
    var id: String { fileName }

    let fileName: String
    let displayName: String
    let colorIndex: Int
    let secondaryColorIndex: Int
    let symbolIndex: Int
}

struct SharedWidgetData: Codable {
    var quizzes: [SharedQuizInfo]
    var quizPoints: Int
}

struct SharedExam: Codable, Identifiable, Hashable {
    let id: UUID
    let title: String
    let examDate: Date
    let quizFileName: String?
}

enum WidgetSharedStore {

    static let appGroupID = "group.ido.Shoquiz-NiOS"

    // MARK: - Symbols

    static var widgetSymbols: [String] {
        var symbols: [String] = [
            "book.fill"
        ]

        // radicand.squareroot requires iOS 26.1+
        if #available(iOS 26.1, *) {
            symbols.append("radicand.squareroot")
        } else {
            symbols.append("radicand.squareroot")
        }

        symbols.append("gamecontroller.fill")

        // apple.terminal.fill requires iOS 17+
        if #available(iOS 17.0, *) {
            symbols.append("apple.terminal.fill")
        } else {
            symbols.append("apple.terminal.fill")
        }

        symbols.append(contentsOf: [
            "atom",
            "music.note",
            "sparkles"
        ])

        // MARK: Shoquiz+ Exclusive Symbols

        symbols.append(contentsOf: [
            "map.fill",
            "sun.max.fill",
            "camera.fill",
            "car.fill",
            "lock.fill",
            "person.fill",
            "network",
            "keyboard.fill",
            "printer.fill",
            "desktopcomputer",
            "laptopcomputer"
        ])

        // figure and figure.2 require iOS 17+
        if #available(iOS 17.0, *) {
            symbols.append("figure")
            symbols.append("figure.2")
        } else {
            symbols.append("figure")
            symbols.append("figure.2")
        }

        return symbols
    }

    // MARK: - Colors

    static let widgetColorNames: [String] = [
        "red",
        "orange",
        "yellow",
        "green",
        "mint",
        "teal",
        "cyan",
        "blue",
        "indigo",
        "purple",
        "pink",
        "brown"
    ]

    // MARK: - Shared Defaults

    private static var defaults: UserDefaults? {
        UserDefaults(
            suiteName: appGroupID
        )
    }

    // MARK: - Widget Data

    static func save(
        _ data: SharedWidgetData
    ) {

        guard let defaults else {
            return
        }

        if let encoded = try? JSONEncoder().encode(data) {

            defaults.set(
                encoded,
                forKey: "sharedWidgetData"
            )
        }
    }

    static func load() -> SharedWidgetData {

        guard
            let defaults,
            let raw = defaults.data(
                forKey: "sharedWidgetData"
            ),
            let decoded = try? JSONDecoder().decode(
                SharedWidgetData.self,
                from: raw
            )
        else {
            return SharedWidgetData(
                quizzes: [],
                quizPoints: 0
            )
        }

        return decoded
    }

    // MARK: - Exams

    static func saveExams(
        _ exams: [SharedExam]
    ) {

        guard let defaults else {
            return
        }

        if let encoded = try? JSONEncoder().encode(
            exams
        ) {

            defaults.set(
                encoded,
                forKey: "sharedExams"
            )
        }
    }

    static func loadExams() -> [SharedExam] {

        guard
            let defaults,
            let raw = defaults.data(
                forKey: "sharedExams"
            ),
            let decoded = try? JSONDecoder().decode(
                [SharedExam].self,
                from: raw
            )
        else {
            return []
        }

        return decoded
    }
}
