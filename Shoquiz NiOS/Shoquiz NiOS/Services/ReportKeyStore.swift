//
//  ReportKeyStore.swift
//  ReportKeyStore
//
//  Created by kat on 10/1/26.
//


import SwiftUI
import Security
import Combine

// MARK: - Keychain for the REPORT key (never hardcode this in the app)

enum ReportKeyStore {
    private static let account = "shoquizReportKey"

    static func load() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var out: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ key: String) {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = Data(key.utf8)
        SecItemAdd(add as CFDictionary, nil)
    }

    static func clear() {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(base as CFDictionary)
    }
}

// MARK: - Models (match the Worker's JSON)

struct ABReport: Decodable {
    struct Totals: Decodable { let users: Int; let events: Int }
    struct Day: Decodable, Identifiable { let day: String; let users: Int; var id: String { day } }
    struct EventCount: Decodable, Identifiable { let name: String; let n: Int; var id: String { name } }
    struct ModeCount: Decodable, Identifiable {
        let mode: String?
        let users: Int
        var id: String { mode ?? "unknown" }
    }
    struct Row: Decodable, Identifiable {
        let variant: String
        let users: Int
        let sessions_per_user: Double?
        let active_days_per_user: Double?
        let quizzes_per_user: Double?
        let completion_rate: Double?
        let abandon_rate: Double?
        let avg_score: Double?
        let avg_stint_sec: Double?
        var id: String { variant }
    }
    struct Lift: Decodable { let sessions: Double?; let days: Double?; let quizzes: Double? }
    struct Experiment: Decodable, Identifiable {
        let name: String
        let rows: [Row]
        let lift: Lift
        var id: String { name }
    }

    let totals: Totals
    let dau: [Day]
    let top_events_7d: [EventCount]
    let users_by_mode: [ModeCount]
    let experiments: [Experiment]
}

// MARK: - Loader

@MainActor
final class AnalyticsReportModel: ObservableObject {
    @Published var report: ABReport?
    @Published var loading = false
    @Published var error: String?
    @Published var hasKey: Bool = ReportKeyStore.load() != nil

    func saveKey(_ key: String) {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        ReportKeyStore.save(trimmed)
        hasKey = true
    }

    func forgetKey() {
        ReportKeyStore.clear()
        hasKey = false
        report = nil
        error = nil
    }

    func load() async {
        guard let key = ReportKeyStore.load() else { hasKey = false; return }
        loading = true
        error = nil
        defer { loading = false }

        var comps = URLComponents(
            url: ABConfig.baseURL.appendingPathComponent("report"),
            resolvingAgainstBaseURL: false
        )!
        comps.queryItems = [URLQueryItem(name: "format", value: "json")]

        var req = URLRequest(url: comps.url!)
        req.timeoutInterval = 30
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            if http.statusCode == 401 {
                self.error = "Wrong report key."
                return
            }
            guard http.statusCode == 200 else {
                self.error = "Server returned \(http.statusCode)."
                return
            }
            report = try JSONDecoder().decode(ABReport.self, from: data)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

// MARK: - View

struct AnalyticsReportView: View {
    @StateObject private var model = AnalyticsReportModel()
    @State private var keyInput = ""

    var body: some View {
        Group {
            if !model.hasKey {
                keyEntry
            } else {
                reportList
            }
        }
        .navigationTitle("A/B Analytics")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if model.hasKey {
                    Menu {
                        Button {
                            Task { await model.load() }
                        } label: {
                            Label("Refresh", systemImage: "arrow.clockwise")
                        }
                        Button(role: .destructive) {
                            model.forgetKey()
                        } label: {
                            Label("Forget Report Key", systemImage: "key.slash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
        }
        .task {
            if model.hasKey { await model.load() }
        }
    }

    // MARK: Key entry

    private var keyEntry: some View {
        Form {
            Section {
                SecureField("Report key", text: $keyInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                Button("Save to Keychain") {
                    model.saveKey(keyInput)
                    keyInput = ""
                    Task { await model.load() }
                }
                .disabled(keyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } footer: {
                Text("This is the REPORT_KEY secret from your Worker, not the ingest key. It's stored in the Keychain on this device only.")
            }
        }
    }

    // MARK: Report

    private var reportList: some View {
        List {
            if let error = model.error {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
            }

            if model.loading && model.report == nil {
                Section { ProgressView("Loading…") }
            }

            if let r = model.report {
                Section("Overview") {
                    statRow("Installs", "\(r.totals.users)")
                    statRow("Events", "\(r.totals.events)")
                }

                if !r.users_by_mode.isEmpty {
                    Section("Installs by library mode") {
                        ForEach(r.users_by_mode) { m in
                            statRow((m.mode ?? "unknown").capitalized, "\(m.users)")
                        }
                    }
                }

                if !r.dau.isEmpty {
                    Section("Active installs per day") {
                        let maxUsers = max(1, r.dau.map(\.users).max() ?? 1)
                        ForEach(r.dau) { d in
                            HStack(spacing: 10) {
                                Text(String(d.day.suffix(5)))
                                    .font(.caption.monospacedDigit())
                                    .frame(width: 48, alignment: .leading)
                                GeometryReader { geo in
                                    Capsule()
                                        .fill(Color.accentColor)
                                        .frame(width: max(4, geo.size.width * CGFloat(d.users) / CGFloat(maxUsers)))
                                }
                                .frame(height: 8)
                                Text("\(d.users)")
                                    .font(.caption.monospacedDigit())
                                    .frame(width: 36, alignment: .trailing)
                            }
                        }
                    }
                }

                ForEach(r.experiments) { exp in
                    Section {
                        if exp.rows.isEmpty {
                            Text("No data yet").foregroundStyle(.secondary)
                        }
                        ForEach(exp.rows) { row in
                            experimentRow(row)
                        }
                    } header: {
                        Text(exp.name)
                    } footer: {
                        Text("Lift ON vs OFF: sessions \(pctSigned(exp.lift.sessions)) · days \(pctSigned(exp.lift.days)) · quizzes \(pctSigned(exp.lift.quizzes)). Greyed = under 100 users.")
                    }
                }

                Section("Top events (7 days)") {
                    ForEach(r.top_events_7d) { e in
                        statRow(e.name, "\(e.n)")
                    }
                }
            }
        }
        .refreshable { await model.load() }
        .overlay {
            if model.loading && model.report != nil {
                ProgressView()
                    .padding(12)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    // MARK: Pieces

    private func statRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .font(.body.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    private func experimentRow(_ row: ABReport.Row) -> some View {
        let low = row.users < 100
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(row.variant)
                    .font(.caption.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(
                        Capsule().fill(row.variant == "ON" ? Color.green.opacity(0.25) : Color.secondary.opacity(0.2))
                    )
                Spacer()
                Text("\(row.users) users")
                    .font(.caption.monospacedDigit())
            }
            Text("Sessions/user \(num(row.sessions_per_user)) · Days/user \(num(row.active_days_per_user)) · Quizzes/user \(num(row.quizzes_per_user))")
                .font(.caption)
            Text("Complete \(pct(row.completion_rate)) · Abandon \(pct(row.abandon_rate)) · Score \(num(row.avg_score, 1)) · Stint \(num(row.avg_stint_sec, 0))s")
                .font(.caption)
        }
        .foregroundStyle(low ? .secondary : .primary)
        .padding(.vertical, 2)
    }

    private func num(_ x: Double?, _ digits: Int = 2) -> String {
        guard let x, x.isFinite else { return "–" }
        return String(format: "%.\(digits)f", x)
    }

    private func pct(_ x: Double?) -> String {
        guard let x, x.isFinite else { return "–" }
        return "\(Int((x * 100).rounded()))%"
    }

    private func pctSigned(_ x: Double?) -> String {
        guard let x, x.isFinite else { return "–" }
        let v = Int((x * 100).rounded())
        return v >= 0 ? "+\(v)%" : "\(v)%"
    }
}
