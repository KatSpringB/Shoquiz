//
//  PhoneWatchSync.swift
//  PhoneWatchSync
//
//  Created by kat on 11/22/26.
//


#if os(iOS) && !targetEnvironment(macCatalyst)
import Foundation
import WatchConnectivity

final class PhoneWatchSync: NSObject, WCSessionDelegate {

    static let shared = PhoneWatchSync()

    private let sentKey = "watchSyncSentSignatures"
    private let baselineKey = "watchSyncBaselineDone"
    private let allowed: Set<String> = ["shoquiz", "shoquizn", "shoquizstudent", "shoquizstudentn"]

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    private var sent: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: sentKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: sentKey) }
    }

    private func signature(_ url: URL) -> String {
        let mod = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        return "\(url.lastPathComponent)|\(Int(mod.timeIntervalSince1970))"
    }

    /// Scans the library and sends anything new to the watch.
    /// The first ever run only records what's already there (no bulk-sending your whole library).
    @MainActor
    func pushAllFromLibrary() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { return }

        let docs = ShoquizViewModel.docs
        guard let walker = FileManager.default.enumerator(
            at: docs,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        var found: [URL] = []
        for case let url as URL in walker {
            let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            let lower = url.lastPathComponent.lowercased()
            if isDir {
                if ["recentlydeleted", "archive", "projects"].contains(lower) || lower.hasSuffix(".shoquizbundle") {
                    walker.skipDescendants()
                }
                continue
            }
            guard allowed.contains(url.pathExtension.lowercased()) else { continue }
            // respect the "unshareable" marker
            if url.deletingPathExtension().lastPathComponent.hasSuffix("ㅤ") { continue }
            found.append(url)
        }

        var known = sent

        if !UserDefaults.standard.bool(forKey: baselineKey) {
            found.forEach { known.insert(signature($0)) }
            sent = known
            UserDefaults.standard.set(true, forKey: baselineKey)
            return
        }

        guard session.isWatchAppInstalled else { return }

        for url in found {
            let sig = signature(url)
            if known.contains(sig) { continue }
            session.transferFile(url, metadata: ["name": url.lastPathComponent])
            known.insert(sig)
        }
        sent = known
    }

    /// Manual "Send to Watch" (ignores the sent-history).
    func sendNow(_ url: URL) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        WCSession.default.transferFile(url, metadata: ["name": url.lastPathComponent])
    }

    // MARK: WCSessionDelegate
    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        guard activationState == .activated else { return }
        Task { @MainActor in self.pushAllFromLibrary() }
    }
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.pushAllFromLibrary() }
    }
}
#endif