//
//  ClassKitGoal.swift
//  ClassKitGoal
//
//  Created by kat on 10/25/26.
//


import Foundation
import ClassKit
import ClassKitUI


// MARK: - Goals teachers can pick in Schoolwork

enum ClassKitGoal: String, CaseIterable {
    case once, times5, times10, strong80, strong90

    enum Kind {
        case repeatRuns(Int)
        case mastery(threshold: Double, streak: Int)
    }

    var kind: Kind {
        switch self {
        case .once:     return .repeatRuns(1)
        case .times5:   return .repeatRuns(5)
        case .times10:  return .repeatRuns(10)
        case .strong80: return .mastery(threshold: 0.8, streak: 2)
        case .strong90: return .mastery(threshold: 0.9, streak: 3)
        }
    }

    var title: String {
        switch self {
        case .once:     return "Complete once"
        case .times5:   return "Complete 5 times"
        case .times10:  return "Complete 10 times"
        case .strong80: return "Get strong (80%+, 2 in a row)"
        case .strong90: return "Get strong (90%+, 3 in a row)"
        }
    }

    var order: Int { Self.allCases.firstIndex(of: self) ?? 0 }
}

private struct AssignmentProgress: Codable {
    var deck: String
    var goalID: String
    var runs = 0
    var streak = 0
    var fraction = 0.0
    var done = false
}

// MARK: - Manager

final class ClassKitManager: NSObject, CLSDataStoreDelegate {

    static let shared = ClassKitManager()

    private let assignmentsKey = "classKitAssignments"
    private let publishedKey = "classKitPublishedDecks"
    private var live: [String: (CLSContext, CLSActivity)] = [:]

    func start() {
        CLSDataStore.shared.delegate = self
    }

    // MARK: Persisted assignments (opened via Schoolwork)

    private var assignments: [String: AssignmentProgress] {
        get {
            guard let d = UserDefaults.standard.data(forKey: assignmentsKey),
                  let v = try? JSONDecoder().decode([String: AssignmentProgress].self, from: d)
            else { return [:] }
            return v
        }
        set {
            if let d = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(d, forKey: assignmentsKey)
            }
        }
    }

    // MARK: Context creation (ClassKit calls this when a path doesn't exist yet)

    private static func pretty(_ fileName: String) -> String {
        (fileName as NSString).deletingPathExtension
            .replacingOccurrences(of: "ㅤ", with: "")
            .trimmingCharacters(in: .whitespaces)
    }

    func createContext(forIdentifier identifier: String,
                       parentContext: CLSContext,
                       parentIdentifierPath: [String]) -> CLSContext? {

        let fullPath = parentIdentifierPath + [identifier]
        guard let deck = fullPath.first else { return nil }

        if fullPath.count == 1 {
            let ctx = CLSContext(type: .quiz, identifier: deck, title: Self.pretty(deck))
            ctx.isAssignable = true
            ctx.topic = .literacyAndWriting
            return ctx
        }

        if fullPath.count == 2, let goal = ClassKitGoal(rawValue: identifier) {
            let ctx = CLSContext(type: .quiz,
                                 identifier: goal.rawValue,
                                 title: "\(Self.pretty(deck)) – \(goal.title)")
            ctx.isAssignable = true
            ctx.topic = .literacyAndWriting
            ctx.displayOrder = goal.order
            return ctx
        }

        return nil
    }

    // MARK: Publish assignable contexts (so teachers see them in Schoolwork)

    private var publishedThisLaunch = Set<String>()

    func publish(files: [URL]) {
        CLSDataStore.shared.delegate = self

        guard UserDefaults.standard.string(forKey: "libraryMode") == LibraryMode.teacher.rawValue else {
            print("ClassKit: not in Teacher mode, skipping publish")
            return
        }

        let fresh = files.map(\.lastPathComponent).filter { !publishedThisLaunch.contains($0) }
        guard !fresh.isEmpty else { return }

        let group = DispatchGroup()

        for deck in fresh {
            publishedThisLaunch.insert(deck)
            for goal in ClassKitGoal.allCases {
                group.enter()
                CLSDataStore.shared.mainAppContext.descendant(
                    matchingIdentifierPath: [deck, goal.rawValue]
                ) { ctx, error in
                    if let ctx {
                        print("ClassKit: context ready ->", ctx.title, "| assignable:", ctx.isAssignable)
                    } else {
                        print("ClassKit: FAILED for", deck, goal.rawValue, "|", error as Any)
                    }
                    group.leave()
                }
            }
        }

        group.notify(queue: .main) {
            CLSDataStore.shared.save { error in
                if let error {
                    print("ClassKit: save FAILED ->", error)
                    return
                }
                print("ClassKit: save OK")

                if let first = fresh.first {
                    CLSDataStore.shared.mainAppContext.descendant(
                        matchingIdentifierPath: [first, ClassKitGoal.once.rawValue]
                    ) { ctx, err in
                        print("ClassKit: read-back ->", ctx?.title as Any,
                              "| assignable:", ctx?.isAssignable as Any,
                              "| parent:", ctx?.parent?.title as Any,
                              "| err:", err as Any)
                    }
                }
            }
        }
    }

    // MARK: Student opens an assignment from Schoolwork

    func openAssignment(path: [String]) {
        guard let deck = path.first else { return }

        if path.count >= 2, ClassKitGoal(rawValue: path[1]) != nil {
            let key = "\(deck)#\(path[1])"
            var all = assignments
            if all[key] == nil {
                all[key] = AssignmentProgress(deck: deck, goalID: path[1])
                assignments = all
            }
        }

        // Reuses your existing shoquiz open-file handler in ContentView
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            NotificationCenter.default.post(
                name: .shoquizOpenFile,
                object: nil,
                userInfo: ["fileName": deck]
            )
        }
    }

    // MARK: Run lifecycle (called from ShoquizViewModel)

    func runStarted(deck: String) {
        DispatchQueue.main.async {
            self.endLive()
            for (key, p) in self.assignments where p.deck == deck && !p.done {
                CLSDataStore.shared.mainAppContext.descendant(
                    matchingIdentifierPath: [deck, p.goalID]
                ) { ctx, _ in
                    guard let ctx else { return }
                    DispatchQueue.main.async {
                        ctx.becomeActive()
                        let activity = ctx.createNewActivity()
                        activity.start()
                        self.live[key] = (ctx, activity)
                    }
                }
            }
        }
    }

    func runAbandoned() {
        DispatchQueue.main.async {
            self.endLive()
            CLSDataStore.shared.save { _ in }
        }
    }

    func runFinished(deck: String, correct: Int, total: Int) {
        guard total > 0 else { return }
        let score = Double(correct) / Double(total)   
        DispatchQueue.main.async {
            var all = self.assignments

            for key in Array(all.keys) {
                guard var p = all[key], p.deck == deck, !p.done,
                      let goal = ClassKitGoal(rawValue: p.goalID) else { continue }

                let before = p.fraction
                p.runs += 1

                switch goal.kind {
                case .repeatRuns(let n):
                    p.fraction = min(1, Double(p.runs) / Double(n))
                case .mastery(let threshold, let streak):
                    p.streak = score >= threshold ? p.streak + 1 : 0
                    p.fraction = max(p.fraction, min(1, Double(p.streak) / Double(streak)))
                }
                p.done = p.fraction >= 1
                all[key] = p

                if let (ctx, activity) = self.live[key] {
                    if p.fraction > before {
                        activity.addProgressRange(fromStart: before, toEnd: p.fraction)
                    }

                    let item = CLSScoreItem(identifier: "score",
                                            title: "Latest score",
                                            score: Double(correct),
                                            maxScore: Double(total))
                    activity.primaryActivityItem = item

                    if p.done {
                        let passed = CLSBinaryItem(identifier: "goal", title: goal.title, type: .passFail)
                        passed.value = true
                        activity.addAdditionalActivityItem(passed)
                    }

                    activity.stop()
                    ctx.resignActive()
                    self.live[key] = nil
                }
            }

            self.assignments = all
            self.endLive()
            CLSDataStore.shared.save { error in
                if let error { print("ClassKit save failed:", error) }
            }
        }
    }

    private func endLive() {
        for (_, pair) in live {
            pair.1.stop()
            pair.0.resignActive()
        }
        live.removeAll()
    }
}
