//
//  ABConfig.swift
//  ABConfig
//
//  Created by kat on 10/1/26.
//


import Foundation
import UIKit
import CryptoKit

// MARK: - Edit these two after you deploy the Worker (Part 4)
enum ABConfig {
    static let baseURL = URL(string: "https://shoquiz-ab.shoquizab.workers.dev")!
    static let ingestKey = "ccb35f204a1b7f5dd84a974dee6ff620"
}

// MARK: - Experiments (adding one later = add a case + an @AppStorage + the worker list)
enum ABExperiment: String, CaseIterable {
    case showGearVariant = "AB_showGearVariant"
    case worksheetScanLibrary = "AB_worksheetscanlibrary"
    case refreshInToolbar = "AB_refreshintoolbar"
    case makerRedesign = "AB_makerredesign"
    case engagement = "AB_engagement"
    case folderNavi = "AB_foldernavi"
    case nonScroll = "AB_nonscroll"
    case symbolsPlus = "AB_symbolsplus"
    case cardExpand = "AB_cardexpand"
    case cardExpandRe = "AB_cardexpandre"
    case circleList = "AB_circlelist"
//    case compactLibraryList = "AB_compactLibraryList"
    case toolbarAssist = "AB_toolbarassist"
    case toolTeacher = "AB_toolteacher"
    case relayout = "AB_relayout"
    case glassyscan = "glassyscan"
    case glassyanki = "glassyanki"
    case useRedesignedScanner = "useRedesignedScanner"
    case ab_liquidGlassFolderCards = "ab_liquidGlassFolderCards"
    case AB_quizLibraryBackground = "quizLibraryBackground"
    case explanationunsup = "explanationunsup"
//    case trophieson = "trophieson"
    var key: String { rawValue }
}

// MARK: - Remote config (rollout %, force on/off, kill switch)
struct ABRemoteConfig: Codable {
    struct Flag: Codable {
        var rollout: Int?     // 0...100, only affects NEW assignments
        var force: String?    // "on" or "off", applied at next launch
    }
    var trackingEnabled: Bool?
    var flags: [String: Flag]?
}

final class ABManager {
    
    
    private static let alwaysOn: Set<ABExperiment> = [
        .relayout, .makerRedesign, .refreshInToolbar, .cardExpand, .explanationunsup, .ab_liquidGlassFolderCards, .useRedesignedScanner
    ]

    private static let alwaysOffKeys: [String] = [
        "AB_compactLibraryList"
    ]
    
    static let shared = ABManager()
    private let d = UserDefaults.standard
    private let cacheKey = "abRemoteConfigCache"

    /// Debug-only manual override for relayout. Set from the debug menu.
    static let relayoutOverrideKey = "AB_relayout_override"

    var installID: String {
        if let id = d.string(forKey: "abInstallID") { return id }
        let id = UUID().uuidString
        d.set(id, forKey: "abInstallID")
        return id
    }

    var remote: ABRemoteConfig {
        guard let data = d.data(forKey: cacheKey),
              let cfg = try? JSONDecoder().decode(ABRemoteConfig.self, from: data)
        else { return ABRemoteConfig() }
        return cfg
    }

    /// Call once at launch, before any view reads the flags.
    func bootstrap() {
        for key in ABManager.alwaysOffKeys {
            d.set(false, forKey: key)
        }

        let cfg = remote
        for e in ABExperiment.allCases {

            // these are always ON, ignoring rollout % and remote force.
            // Only exception: a manual override set from the debug menu (DEBUG builds only).
            if ABManager.alwaysOn.contains(e) {
                #if DEBUG
                if d.object(forKey: ABManager.relayoutOverrideKey) != nil {
                    d.set(d.bool(forKey: ABManager.relayoutOverrideKey), forKey: e.key)
                    continue
                }
                #endif
                d.set(true, forKey: e.key)
                continue
            }

            let flag = cfg.flags?[e.key]

            // Existing users keep what they have. Only unassigned flags get bucketed.
            if d.object(forKey: e.key) == nil {
                let rollout = min(100, max(0, flag?.rollout ?? 50))
                d.set(bucket(e) < rollout, forKey: e.key)
            }

            switch flag?.force {
            case "on": d.set(true, forKey: e.key)
            case "off": d.set(false, forKey: e.key)
            default: break
            }
        }
        refreshRemoteConfig()
    }

    func variants() -> [String: Bool] {
        Dictionary(uniqueKeysWithValues: ABExperiment.allCases.map { ($0.key, d.bool(forKey: $0.key)) })
    }

    // Stable across launches (unlike Swift's hashValue).
    private func bucket(_ e: ABExperiment) -> Int {
        let digest = SHA256.hash(data: Data("\(installID):\(e.key)".utf8))
        let n = digest.prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        return Int(n % 100)
    }

    private func refreshRemoteConfig() {
        var req = URLRequest(url: ABConfig.baseURL.appendingPathComponent("config"))
        req.timeoutInterval = 10
        URLSession.shared.dataTask(with: req) { [cacheKey] data, resp, _ in
            guard let data,
                  (resp as? HTTPURLResponse)?.statusCode == 200,
                  (try? JSONDecoder().decode(ABRemoteConfig.self, from: data)) != nil
            else { return }
            UserDefaults.standard.set(data, forKey: cacheKey)   // used next launch
        }.resume()
    }
}

// MARK: - Analytics
final class Analytics {
    static let shared = Analytics()

    struct Event: Codable {
        let id: String
        let name: String
        let ts: Double
        let session: String
        let install: String
        let props: [String: String]
        let variants: [String: Bool]
        let appVersion: String
        let os: String
        let mode: String
    }

    private let q = DispatchQueue(label: "shoquiz.analytics")
    private var pending: [Event] = []
    private var inFlight = false
    private var sessionID = UUID().uuidString
    private var activeSince: Date?
    private var lastBackground: Date?

    private let fileURL: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("analytics-queue.json")
    }()

    /// Off for: Xcode debug builds, opt-out, Simple (kids) mode, your own dme device, remote kill switch.
    var isEnabled: Bool {
        let d = UserDefaults.standard
        #if DEBUG
        if !d.bool(forKey: "analyticsInDebug") { return false }
        #endif
        if d.bool(forKey: "analyticsOptOut") { return false }
        if d.string(forKey: "libraryMode") == "simple" { return false }
        if d.bool(forKey: "debugMeEverything") { return false }
        if ABManager.shared.remote.trackingEnabled == false { return false }
        return true
    }

    func start() {
        q.async { self.load() }
        let nc = NotificationCenter.default
        nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { _ in
            self.didBecomeActive()
        }
        nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil) { _ in
            self.didEnterBackground()
        }
    }

    /// props values can be Int/Bool/Double/String; they're sent as strings.
    func track(_ name: String, _ props: [String: Any] = [:]) {
        let mapped = props.mapValues { "\($0)" }
        q.async { self.append(name, mapped) }
    }

    func flush() { q.async { self.flushOnQueue() } }

    // MARK: Sessions
    private func didBecomeActive() {
        q.async {
            self.activeSince = Date()
            let isNewSession = self.lastBackground.map { Date().timeIntervalSince($0) > 1800 } ?? true
            if isNewSession {
                self.sessionID = UUID().uuidString
                self.append("session_start", [:])
            }
            self.flushOnQueue()
        }
    }

    private func didEnterBackground() {
        let bg = UIApplication.shared.beginBackgroundTask(expirationHandler: nil)
        q.async {
            let seconds = self.activeSince.map { Int(Date().timeIntervalSince($0)) } ?? 0
            self.activeSince = nil
            self.lastBackground = Date()
            self.append("foreground_end", ["seconds": String(seconds)])
            self.flushOnQueue {
                DispatchQueue.main.async { UIApplication.shared.endBackgroundTask(bg) }
            }
        }
    }

    // MARK: Queue (always on `q`)
    private func append(_ name: String, _ props: [String: String]) {
        guard isEnabled else { return }
        let info = Bundle.main.infoDictionary
        let version = "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
        pending.append(Event(
            id: UUID().uuidString,
            name: name,
            ts: Date().timeIntervalSince1970,
            session: sessionID,
            install: ABManager.shared.installID,
            props: props,
            variants: ABManager.shared.variants(),
            appVersion: version,
            os: UIDevice.current.systemVersion,
            mode: UserDefaults.standard.string(forKey: "libraryMode") ?? "normal"
        ))
        if pending.count > 2000 { pending.removeFirst(pending.count - 2000) }
        persist()
        if pending.count >= 20 { flushOnQueue() }
    }

    private func flushOnQueue(_ onDone: (() -> Void)? = nil) {
        guard isEnabled, !inFlight, !pending.isEmpty else { onDone?(); return }
        let batch = Array(pending.prefix(100))
        inFlight = true

        var req = URLRequest(url: ABConfig.baseURL.appendingPathComponent("ingest"))
        req.httpMethod = "POST"
        req.timeoutInterval = 15
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(ABConfig.ingestKey, forHTTPHeaderField: "x-app-key")
        req.httpBody = try? JSONEncoder().encode(["events": batch])

        URLSession.shared.dataTask(with: req) { _, resp, err in
            self.q.async {
                self.inFlight = false
                if err == nil, let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) {
                    let sent = Set(batch.map { $0.id })
                    self.pending.removeAll { sent.contains($0.id) }
                    self.persist()
                    if !self.pending.isEmpty { self.flushOnQueue(onDone); return }
                }
                onDone?()
            }
        }.resume()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(pending) { try? data.write(to: fileURL, options: .atomic) }
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let saved = try? JSONDecoder().decode([Event].self, from: data) else { return }
        pending = saved + pending
    }
}
