//
//  WatchQuizStyle.swift
//  WatchQuizStyle
//
//  Created by kat.
//
import SwiftUI

enum WatchCardSymbol {
    case system(String)
    case custom(String)

    @ViewBuilder
    var image: some View {
        switch self {
        case .system(let name):
            Image(systemName: name)
        case .custom(let name):
            Image(name)
        }
    }
}

enum WatchQuizStyle {

    // Same order as the iPhone app's cardColors (minus the Plus-only custom accent)
    static let colors: [Color] = [
        .red, .orange, .yellow, .green, .mint, .teal,
        .cyan, .blue, .indigo, .purple, .pink, .brown
    ]

    // Same logic and order as the iPhone's cardSymbols.
    // The watch has no Shoquiz+ check, so it always gets the full (Plus) list.
    static let symbols: [WatchCardSymbol] = {
        var symbols: [WatchCardSymbol] = [
            .system("book.fill")
        ]

        if #available(watchOS 26.1, *) {
            symbols.append(.system("radicand.squareroot"))
        } else {
            symbols.append(.custom("radicand.squareroot"))
        }

        symbols.append(.system("gamecontroller.fill"))

        if #available(watchOS 10.0, *) {
            symbols.append(.system("apple.terminal.fill"))
        } else {
            symbols.append(.custom("apple.terminal.fill"))
        }

        symbols.append(contentsOf: [
            .system("atom"),
            .system("music.note"),
            .system("sparkles")
        ])

        symbols.append(contentsOf: [
            .system("map.fill"),
            .system("sun.max.fill"),
            .system("camera.fill"),
            .system("car.fill"),
            .system("lock.fill"),
            .system("person.fill"),
            .system("network"),
            .system("keyboard.fill"),
            .system("printer.fill"),
            .system("desktopcomputer"),
            .system("laptopcomputer")
        ])

        if #available(watchOS 10.0, *) {
            symbols.append(.system("figure"))
            symbols.append(.system("figure.2"))
        } else {
            symbols.append(.custom("figure"))
            symbols.append(.custom("figure.2"))
        }

        symbols.append(contentsOf: [
            .system("keyboard.fill"),
            .system("printer.fill"),
            .system("desktopcomputer"),
            .system("laptopcomputer")
        ])

        return symbols
    }()

    private static func colorKey(_ name: String) -> String { "quizColor-\(name)" }
    private static func symbolKey(_ name: String) -> String { "quizSymbol-\(name)" }

    static func colorIndex(for name: String) -> Int {
        let key = colorKey(name)
        if let i = UserDefaults.standard.object(forKey: key) as? Int, colors.indices.contains(i) {
            return i
        }
        let random = Int.random(in: colors.indices)
        UserDefaults.standard.set(random, forKey: key)
        return random
    }

    static func symbolIndex(for name: String) -> Int {
        let key = symbolKey(name)
        if let i = UserDefaults.standard.object(forKey: key) as? Int, symbols.indices.contains(i) {
            return i
        }
        UserDefaults.standard.set(0, forKey: key)   // book.fill, like the phone
        return 0
    }

    static func setColorIndex(_ i: Int, for name: String) {
        UserDefaults.standard.set(i, forKey: colorKey(name))
    }

    static func setSymbolIndex(_ i: Int, for name: String) {
        UserDefaults.standard.set(i, forKey: symbolKey(name))
    }

    static func clear(_ name: String) {
        UserDefaults.standard.removeObject(forKey: colorKey(name))
        UserDefaults.standard.removeObject(forKey: symbolKey(name))
    }
}
