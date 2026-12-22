//
//  TrialManager.swift
//  TrialManager
//
//  Created by kat on 11/19/26.
//


import SwiftUI
import Combine
import Security

final class TrialManager: ObservableObject {
    static let shared = TrialManager()
    static let trialDays = 14

    private let account = "shoquiz.plus.trialStart"
    @Published private(set) var startDate: Date?

    private init() { startDate = readStart() }

    var hasStarted: Bool { startDate != nil }

    var endDate: Date? {
        guard let s = startDate else { return nil }
        return Calendar.current.date(byAdding: .day, value: Self.trialDays, to: s)
    }

    var isTrialActive: Bool {
        guard let s = startDate, let e = endDate else { return false }
        let now = Date()
        return now >= s && now < e   // now < s means clock was rolled back -> not active
    }

    var daysLeft: Int {
        guard isTrialActive, let e = endDate else { return 0 }
        return max(0, Int(ceil(e.timeIntervalSinceNow / 86400)))
    }

    func startTrial() {
        guard startDate == nil else { return }
        let now = Date()
        save(now)
        startDate = now
    }

    /// Call when app returns to foreground so UI updates when the trial runs out
    func refresh() {
        startDate = readStart()
        objectWillChange.send()
    }

    // MARK: Keychain (survives delete/reinstall)
    private func baseQuery() -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: Bundle.main.bundleIdentifier ?? "shoquiz",
         kSecAttrAccount as String: account]
    }

    private func readStart() -> Date? {
        var q = baseQuery()
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        if SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
           let d = out as? Data,
           let s = String(data: d, encoding: .utf8),
           let t = TimeInterval(s) {
            return Date(timeIntervalSince1970: t)
        }
        let t = UserDefaults.standard.double(forKey: account) // fallback
        return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }

    private func save(_ date: Date) {
        let data = String(date.timeIntervalSince1970).data(using: .utf8)!
        SecItemDelete(baseQuery() as CFDictionary)
        var q = baseQuery()
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(q as CFDictionary, nil)
        UserDefaults.standard.set(date.timeIntervalSince1970, forKey: account)
    }
}
