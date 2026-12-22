//
//  WatchQuizItem.swift
//  WatchQuizItem
//
//  Created by kat on 11/22/26.
//


import Foundation
import Combine
import WatchConnectivity
import WidgetKit

struct WatchQuizItem: Identifiable, Hashable {
    let id: String
    let title: String
    let url: URL
}

final class WatchStore: NSObject, ObservableObject, WCSessionDelegate {

    /// Publishes the quiz list (title, color, symbol) to the complication.
    func publishToWidgets() {
        let shared = quizzes.map {
            SharedWatchQuiz(
                id: $0.id,
                title: $0.title,
                colorIndex: WatchQuizStyle.colorIndex(for: $0.id),
                symbolIndex: WatchQuizStyle.symbolIndex(for: $0.id)
            )
        }

        let previous = WatchWidgetShared.load()

        WatchWidgetShared.save(shared)
        WidgetCenter.shared.reloadAllTimelines()

        // The watch face editor caches its list of quiz options.
        // Flush it whenever the set of quizzes (or their titles) changes.
        if previous.map(\.id) != shared.map(\.id) ||
            previous.map(\.title) != shared.map(\.title) {
            WidgetCenter.shared.invalidateConfigurationRecommendations()
        }
    }
    
    static let shared = WatchStore()

    @Published var quizzes: [WatchQuizItem] = []

    private let folder: URL = {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("Quizzes", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    override init() {
        super.init()
        reload()
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    func reload() {
        let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        quizzes = items
            .filter { $0.pathExtension.lowercased().hasPrefix("shoquiz") }
            .map { url in
                var title = url.deletingPathExtension().lastPathComponent
                if title.hasSuffix("ㅤ") { title = String(title.dropLast()).trimmingCharacters(in: .whitespaces) }
                return WatchQuizItem(id: url.lastPathComponent, title: title, url: url)
            }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }

        publishToWidgets()
    }

    /// Writes a built-in "Benjamin Franklin" demo quiz into the watch's quiz folder.
    func addDemoQuiz() {
        func choice(_ prompt: String, correct: String, wrong: [String]) -> (String, [String: Any]) {
            (prompt, [
                "type": ["2choice"],
                "prompts": [prompt],
                "checkanswers": [correct],
                "wronganswers": wrong
            ])
        }

        let typedPrompt = "In which city did Franklin publish Poor Richard's Almanack?"
        let blankPrompt = "Franklin published ____ Almanack."

        var questions: [String: [String: Any]] = [:]

        let choices: [(String, [String: Any])] = [
            choice("In which city was Benjamin Franklin born?",
                   correct: "Boston",
                   wrong: ["Philadelphia", "New York", "London"]),
            choice("In what year was Franklin born?",
                   correct: "1706",
                   wrong: ["1690", "1732", "1776"]),
            choice("Which invention is Franklin famous for?",
                   correct: "Lightning rod",
                   wrong: ["Telephone", "Steam engine", "Light bulb"]),
            choice("Which of these did Franklin also invent?",
                   correct: "Bifocal glasses",
                   wrong: ["Telescope", "Compass", "Printing press"]),
            choice("Franklin appears on which US bill?",
                   correct: "$100 bill",
                   wrong: ["$1 bill", "$20 bill", "$50 bill"]),
            choice("Franklin served as US ambassador to which country?",
                   correct: "France",
                   wrong: ["Spain", "Russia", "Germany"])
        ]
        for (key, value) in choices { questions[key] = value }

        questions[typedPrompt] = [
            "type": ["typed"],
            "prompts": [typedPrompt],
            "answers": ["Philadelphia"]
        ]

        questions[blankPrompt] = [
            "type": ["blank"],
            "prompts": [blankPrompt],
            "start": ["Franklin published"],
            "blank": ["Poor Richard's"],
            "end": ["Almanack."]
        ]

        let payload: [String: Any] = [
            "title": "Benjamin Franklin",
            "questions": questions
        ]

        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted]) else { return }
        let dest = folder.appendingPathComponent("Benjamin Franklin.shoquizn")
        try? data.write(to: dest, options: .atomic)
        reload()
    }
    
    /// Saves a quiz made on the watch into the watch's quiz folder.
    @discardableResult
    func saveQuiz(data: Data, title: String) -> Bool {
        let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let safe = title.components(separatedBy: invalid).joined(separator: "-")
        let base = safe.isEmpty ? "Untitled Quiz" : safe

        var candidate = "\(base).shoquizn"
        var attempt = 2
        while FileManager.default.fileExists(atPath: folder.appendingPathComponent(candidate).path) {
            candidate = "\(base) \(attempt).shoquizn"
            attempt += 1
        }

        do {
            try data.write(to: folder.appendingPathComponent(candidate), options: .atomic)
            reload()
            return true
        } catch {
            return false
        }
    }
    
    func delete(_ item: WatchQuizItem) {
        try? FileManager.default.removeItem(at: item.url)
        reload()
    }

    // MARK: WCSessionDelegate
    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {}

    func session(_ session: WCSession, didReceive file: WCSessionFile) {
        // The incoming temp file is deleted when this returns, so copy synchronously.
        let name = (file.metadata?["name"] as? String) ?? file.fileURL.lastPathComponent
        let dest = folder.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: dest)
        try? FileManager.default.copyItem(at: file.fileURL, to: dest)
        DispatchQueue.main.async { self.reload() }
    }
}
