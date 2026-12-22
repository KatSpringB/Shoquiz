//
//  ExportMethod.swift
//  Git-Y
//
//  Created by kat on 11/25/26.
//


import SwiftUI
import AppKit
import FoundationModels

enum ExportMethod: String, CaseIterable, Identifiable {
    case debugging
    case releaseTesting = "release-testing"
    case appStoreConnect = "app-store-connect"
    var id: String { rawValue }
    var label: String {
        switch self {
        case .debugging: "Development"
        case .releaseTesting: "Ad Hoc"
        case .appStoreConnect: "App Store Connect"
        }
    }
}

enum BuildKind: String { case xcarchive, ipa, tipa }
enum SyncAction { case publish, pull, push, fetch }

enum UploadAuth: String { case apiKey, appleID }

enum UploadPlatform: String, CaseIterable, Identifiable {
    case ios, appletvos, visionos, macos
    var id: String { rawValue }
    var label: String {
        switch self {
        case .ios: "iOS"
        case .appletvos: "tvOS"
        case .visionos: "visionOS"
        case .macos: "macOS (.pkg)"
        }
    }
}

@Generable
struct GeneratedCommit {
    @Guide(description: "Imperative-mood subject line, under 60 characters, no trailing period")
    var summary: String
    @Guide(description: "Short body explaining what changed and why, as 1 to 4 sentences or brief bullet lines")
    var details: String
}

struct ChangedFile: Identifiable, Hashable {
    let path: String
    let oldPath: String?
    let code: String          // M A D R ?
    var id: String { path }
    var name: String { (path as NSString).lastPathComponent }
    var folder: String { (path as NSString).deletingLastPathComponent }
}

struct CommitInfo: Identifiable, Hashable {
    let id: String
    let author: String
    let date: String
    let subject: String
}

struct CommitDetail {
    let hash: String
    let shortHash: String
    let author: String
    let date: String
    let subject: String
    let body: String
}

struct BranchInfo: Identifiable, Hashable {
    var name: String
    var isCurrent: Bool
    var isLocal: Bool
    var isRemote: Bool
    var ahead: Int
    var behind: Int
    var date: String
    var subject: String
    var id: String { name }
}

struct UndoInfo {
    let summary: String
    let details: String
}

@MainActor @Observable
final class PublisherModel {
    // Repo / branch
    var repoURL: URL?
    var recentRepos: [String] = UserDefaults.standard.stringArray(forKey: "recentRepos") ?? []
    var branch = ""
    var branches: [String] = []
    var branchInfos: [BranchInfo] = []
    var hasUpstream = false
    var ahead = 0
    var behind = 0
    var lastFetched: Date?

    // Changes
    var files: [ChangedFile] = []
    var unchecked: Set<String> = []
    var selectedFile: String?
    var changesDiff: FileDiff?

    // History
    var commits: [CommitInfo] = []
    var selectedCommit: String?
    var commitDetail: CommitDetail?
    var commitFiles: [FileDiff] = []
    var selectedCommitFile: String?

    // Commit box
    var summary = ""
    var details = ""
    var generating = false
    var lastCommit: UndoInfo?

    // Build settings
    var scheme = UserDefaults.standard.string(forKey: "scheme") ?? ""
    var teamID = UserDefaults.standard.string(forKey: "teamID") ?? ""
    var exportMethod: ExportMethod = .debugging

    // Upload to App Store Connect
    var uploadFile: URL?
    var lastIPA: URL?
    var uploadAuth: UploadAuth = UploadAuth(rawValue: UserDefaults.standard.string(forKey: "uploadAuth") ?? "") ?? .apiKey
    var uploadPlatform: UploadPlatform = UploadPlatform(rawValue: UserDefaults.standard.string(forKey: "uploadPlatform") ?? "") ?? .ios
    var apiKeyPath = UserDefaults.standard.string(forKey: "apiKeyPath") ?? ""
    var issuerID = UserDefaults.standard.string(forKey: "issuerID") ?? ""
    var appleID = UserDefaults.standard.string(forKey: "appleID") ?? ""
    var ascProvider = UserDefaults.standard.string(forKey: "ascProvider") ?? ""
    var uploadAfterBuild = UserDefaults.standard.bool(forKey: "uploadAfterBuild")

    /// Key ID parsed from Apple's download name: AuthKey_<KeyID>.p8
    var apiKeyID: String? {
        let name = (apiKeyPath as NSString).lastPathComponent
        guard name.hasPrefix("AuthKey_"), name.hasSuffix(".p8"), name.count > 11 else { return nil }
        return String(name.dropFirst(8).dropLast(3))
    }

    // Xcode project
    var projectPath: String?
    var schemes: [String] = []

    private var projectArg: String {
        guard let p = projectPath else { return "" }
        return (p as NSString).pathExtension == "xcworkspace" ? "-workspace \(q(p))" : "-project \(q(p))"
    }

    var projectName: String {
        projectPath.map { ($0 as NSString).lastPathComponent } ?? "None"
    }

    
    // Quiz index (public/quizzes/index.json inside the selected repo)
    var hasQuizIndex = false

    var quizIndexURL: URL? {
        repoURL?.appendingPathComponent("public/quizzes/index.json")
    }

    func refreshQuizIndex() {
        guard let u = quizIndexURL else { hasQuizIndex = false; return }
        hasQuizIndex = FileManager.default.fileExists(atPath: u.path)
    }
    
    // Output
    var log = ""
    var showLog = false
    var busy: String?

    // Derived
    /// Commits at the top of the history that haven't been pushed yet.
    var unpushed: Set<String> {
        hasUpstream ? Set(commits.prefix(ahead).map(\.id)) : []
    }

    var selectedCommitDiff: FileDiff? {
        commitFiles.first { $0.id == selectedCommitFile } ?? commitFiles.first
    }

    init() {
        if let p = UserDefaults.standard.string(forKey: "repoPath") {
            setRepo(URL(fileURLWithPath: p), keepScheme: true)
        }
    }

    // MARK: Helpers

    private func append(_ s: String) {
        log += s
        if log.count > 80_000 { log = String(log.suffix(60_000)) }
    }

    /// Quiet git call (not logged).
    private func git(_ args: String) async -> ShellResult {
        await Shell.run("git --no-optional-locks \(args)", in: repoURL)
    }

    /// Logged command.
    private func sh(_ cmd: String) async -> ShellResult {
        append("$ \(cmd)\n")
        return await Shell.run(cmd, in: repoURL) { [weak self] s in
            Task { @MainActor in self?.append(s) }
        }
    }

    /// Logged command that adds a hint on GitHub auth failures.
    private func shGit(_ cmd: String) async -> ShellResult {
        let r = await sh(cmd)
        if r.output.contains("could not read Username") || r.output.contains("Authentication failed") {
            append("\n↳ Git has no GitHub login. In Terminal run:\n    gh auth login\n    gh auth setup-git\n")
        }
        return r
    }

    private func persistBuildSettings() {
        UserDefaults.standard.set(scheme, forKey: "scheme")
        UserDefaults.standard.set(teamID, forKey: "teamID")
    }

    // MARK: Repo management

    func addRepo() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.canChooseFiles = false
        p.prompt = "Add Repository"
        if p.runModal() == .OK, let u = p.url { setRepo(u) }
    }

    func setRepo(_ url: URL, keepScheme: Bool = false) {
        repoURL = url
        refreshQuizIndex()
        UserDefaults.standard.set(url.path, forKey: "repoPath")
        recentRepos.removeAll { $0 == url.path }
        recentRepos.insert(url.path, at: 0)
        recentRepos = Array(recentRepos.prefix(10))
        UserDefaults.standard.set(recentRepos, forKey: "recentRepos")

        unchecked = []; selectedFile = nil; selectedCommit = nil; lastCommit = nil
        changesDiff = nil; commitDetail = nil; commitFiles = []; selectedCommitFile = nil

        let saved = (UserDefaults.standard.dictionary(forKey: "projectPaths") as? [String: String])?[url.path]
        if let saved, FileManager.default.fileExists(atPath: saved) {
            setProject(URL(fileURLWithPath: saved), keepScheme: keepScheme)
        } else if let found = detectProject(in: url) {
            setProject(found)
        } else {
            projectPath = nil
            schemes = []
        }
        Task { await reload() }
    }

    // MARK: Xcode project selection

    func chooseProject() {
        let p = NSOpenPanel()
        p.canChooseFiles = true
        p.canChooseDirectories = true          // .xcodeproj/.xcworkspace are packages (folders)
        p.allowsMultipleSelection = false
        p.treatsFilePackagesAsDirectories = false
        p.directoryURL = repoURL
        p.message = "Select an .xcodeproj or .xcworkspace"
        p.prompt = "Choose Project"
        guard p.runModal() == .OK, let u = p.url else { return }

        if ["xcodeproj", "xcworkspace"].contains(u.pathExtension) {
            setProject(u)
        } else if let found = detectProject(in: u) {
            setProject(found)               // picked a normal folder: use the project inside it
        } else {
            showLog = true
            append("No .xcodeproj or .xcworkspace found in \(u.lastPathComponent).\n")
        }
    }

    func setProject(_ url: URL, keepScheme: Bool = false) {
        projectPath = url.path
        if let repoURL {
            var d = (UserDefaults.standard.dictionary(forKey: "projectPaths") as? [String: String]) ?? [:]
            d[repoURL.path] = url.path
            UserDefaults.standard.set(d, forKey: "projectPaths")
        }
        if !keepScheme { scheme = url.deletingPathExtension().lastPathComponent }
        schemes = []
        Task { await loadSchemes() }
    }

    func loadSchemes() async {
        guard projectPath != nil else { return }
        let r = await Shell.run("xcodebuild -list -json \(projectArg)", in: repoURL)
        guard let s = r.output.firstIndex(of: "{"),
              let e = r.output.lastIndex(of: "}"), s < e,
              let data = String(r.output[s...e]).data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return }
        let inner = (obj["workspace"] as? [String: Any]) ?? (obj["project"] as? [String: Any])
        let list = inner?["schemes"] as? [String] ?? []
        schemes = list
        if !list.isEmpty, !list.contains(scheme) { scheme = list[0] }
    }

    private func detectProject(in repo: URL) -> URL? {
        guard let e = FileManager.default.enumerator(
            at: repo, includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return nil }

        var found: [URL] = []
        for case let u as URL in e {
            let depth = u.pathComponents.count - repo.pathComponents.count
            let p = u.path
            if depth > 3 || p.contains("/Pods/") || p.contains("/Carthage/") || p.contains("/node_modules/") {
                e.skipDescendants(); continue
            }
            if ["xcworkspace", "xcodeproj"].contains(u.pathExtension) { found.append(u) }
        }
        // Shallowest wins; workspace beats project at the same depth.
        return found.min { a, b in
            let da = a.pathComponents.count, db = b.pathComponents.count
            if da != db { return da < db }
            return a.pathExtension == "xcworkspace" && b.pathExtension != "xcworkspace"
        }
    }

    // MARK: Refresh

    func reload() async {
        guard repoURL != nil else { return }
        refreshQuizIndex()
        let inside = await git("rev-parse --is-inside-work-tree")
        guard inside.status == 0 else {
            branch = ""; branches = []; branchInfos = []; files = []; commits = []
            changesDiff = nil; commitDetail = nil; commitFiles = []
            append("⚠️ \(inside.output)")
            return
        }
        await refreshBranch()
        await refreshStatus()
        await refreshHistory()
        refreshLastFetched()
    }

    func refreshBranch() async {
        let b = await git("branch --show-current")
        let name = b.output.trimmed
        branch = name.isEmpty ? "detached HEAD" : name

        await loadBranchInfos()

        let counts = await git("rev-list --left-right --count '@{u}...HEAD'")
        if counts.status == 0 {
            let parts = counts.output.split(whereSeparator: { $0 == "\t" || $0 == " " || $0.isNewline })
            if parts.count == 2 {
                behind = Int(parts[0]) ?? 0
                ahead = Int(parts[1]) ?? 0
                hasUpstream = true
                return
            }
        }
        hasUpstream = false; ahead = 0; behind = 0
    }

    func refreshStatus() async {
        let r = await git("status --porcelain=v1 -z -uall")
        guard r.status == 0 else { return }
        let parts = r.output.components(separatedBy: "\0")
        var result: [ChangedFile] = []
        var i = 0
        while i < parts.count {
            let e = parts[i]; i += 1
            guard e.count > 3 else { continue }
            let x = e[e.startIndex]
            let y = e[e.index(after: e.startIndex)]
            let path = String(e.dropFirst(3))
            var old: String?
            if (x == "R" || x == "C" || y == "R" || y == "C"), i < parts.count {
                old = parts[i]; i += 1
            }
            let code: String
            if x == "?" { code = "?" }
            else if x == "D" || y == "D" { code = "D" }
            else if x == "A" { code = "A" }
            else if x == "R" || y == "R" { code = "R" }
            else { code = "M" }
            result.append(ChangedFile(path: path, oldPath: old, code: code))
        }
        files = result
        unchecked = unchecked.intersection(Set(files.map(\.path)))
        if selectedFile == nil || !files.contains(where: { $0.path == selectedFile }) {
            selectedFile = files.first?.path
        }
        await loadDiff()
    }

    /// Loads the diff for the selected file in the Changes tab.
    func loadDiff() async {
        guard let f = files.first(where: { $0.path == selectedFile }) ?? files.first else {
            changesDiff = nil; return
        }
        let text: String
        if f.code == "?" {
            text = await git("-c core.quotepath=false diff --no-index --no-ext-diff -- /dev/null \(q(f.path))").output
        } else {
            var paths = q(f.path)
            if let o = f.oldPath { paths += " " + q(o) }
            let r = await git("-c core.quotepath=false diff HEAD -M --no-ext-diff -- \(paths)")
            text = r.status == 0
                ? r.output
                : await git("-c core.quotepath=false diff --no-ext-diff -- \(paths)").output
        }
        changesDiff = DiffParser.parse(String(text.prefix(1_500_000))).first
            ?? FileDiff(id: f.path, path: f.path, status: f.code)
    }

    func refreshHistory() async {
        let r = await git("log -n 200 --pretty=format:'%H%x1f%an%x1f%ar%x1f%s'")
        guard r.status == 0 else { commits = []; return }
        commits = r.output.split(whereSeparator: \.isNewline).compactMap { line in
            let p = line.components(separatedBy: "\u{1F}")
            guard p.count == 4 else { return nil }
            return CommitInfo(id: p[0], author: p[1], date: p[2], subject: p[3])
        }
    }

    /// Loads header info and the per-file diffs for the selected commit.
    func loadCommitDiff() async {
        guard let id = selectedCommit ?? commits.first?.id else {
            commitDetail = nil; commitFiles = []; selectedCommitFile = nil
            return
        }
        selectedCommit = id

        let meta = await git("show -s --format=\(q("%H%x1f%h%x1f%an%x1f%ar%x1f%s%x1f%b")) \(q(id))")
        guard id == selectedCommit else { return }
        let parts = meta.output.components(separatedBy: "\u{1F}")
        if parts.count >= 6 {
            commitDetail = CommitDetail(
                hash: parts[0].trimmed,
                shortHash: parts[1],
                author: parts[2],
                date: parts[3],
                subject: parts[4],
                body: parts[5...].joined(separator: "\u{1F}").trimmed
            )
        }

        let r = await git("-c core.quotepath=false show --first-parent --format= -M --no-ext-diff --patch \(q(id))")
        guard id == selectedCommit else { return }
        commitFiles = DiffParser.parse(String(r.output.prefix(1_500_000)))
        selectedCommitFile = commitFiles.first?.id
    }

    func refreshLastFetched() {
        guard let repoURL else { return }
        let path = repoURL.appendingPathComponent(".git/FETCH_HEAD").path
        lastFetched = (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date
    }

    // MARK: Sync

    var syncAction: SyncAction {
        if !hasUpstream { return .publish }
        if behind > 0 { return .pull }
        if ahead > 0 { return .push }
        return .fetch
    }

    var syncTitle: String {
        switch syncAction {
        case .publish: "Publish branch"
        case .pull: "Pull origin"
        case .push: "Push origin"
        case .fetch: "Fetch origin"
        }
    }

    var syncSubtitle: String {
        if syncAction == .publish { return "Publish this branch to GitHub" }
        guard let d = lastFetched else { return "Never fetched" }
        return "Last fetched " + RelativeDateTimeFormatter().localizedString(for: d, relativeTo: .now)
    }

    var syncIcon: String {
        switch syncAction {
        case .publish: "arrow.up.to.line"
        case .pull: "arrow.down"
        case .push: "arrow.up"
        case .fetch: "arrow.triangle.2.circlepath"
        }
    }

    func sync() async {
        switch syncAction {
        case .publish, .push: await push()
        case .pull: await pull()
        case .fetch: await fetch()
        }
    }

    func fetch() async {
        guard repoURL != nil else { return }
        busy = "Fetching…"; showLog = true; defer { busy = nil }
        _ = await shGit("git fetch --all --prune")
        await reload()
    }

    func pull() async {
        guard repoURL != nil else { return }
        busy = "Pulling…"; showLog = true; defer { busy = nil }
        _ = await shGit("git pull --ff-only")
        await reload()
    }

    func push() async {
        guard repoURL != nil else { return }
        busy = "Pushing…"; showLog = true; defer { busy = nil }
        _ = await shGit("git push -u origin HEAD")
        await reload()
    }

    // MARK: Branch management

    /// Reads every local branch and every origin branch in one call.
    func loadBranchInfos() async {
        guard repoURL != nil else { return }
        let fmt = "%(refname)%1f%(HEAD)%1f%(upstream:track,nobracket)%1f%(committerdate:relative)%1f%(subject)"
        let r = await git("for-each-ref --sort=-committerdate --format=\(q(fmt)) refs/heads refs/remotes/origin")
        guard r.status == 0 else { return }

        var map: [String: BranchInfo] = [:]
        var order: [String] = []

        for line in r.output.split(whereSeparator: \.isNewline) {
            let p = line.components(separatedBy: "\u{1F}")
            guard p.count == 5 else { continue }
            let ref = p[0]

            if ref.hasPrefix("refs/heads/") {
                let name = String(ref.dropFirst("refs/heads/".count))
                let (a, b) = parseTrack(p[2])
                let existing = map[name]
                map[name] = BranchInfo(
                    name: name, isCurrent: p[1] == "*", isLocal: true,
                    isRemote: existing?.isRemote ?? false,
                    ahead: a, behind: b, date: p[3], subject: p[4]
                )
                if existing == nil { order.append(name) }
            } else if ref.hasPrefix("refs/remotes/origin/") {
                let name = String(ref.dropFirst("refs/remotes/origin/".count))
                if name == "HEAD" { continue }
                if var e = map[name] {
                    e.isRemote = true
                    map[name] = e
                } else {
                    map[name] = BranchInfo(
                        name: name, isCurrent: false, isLocal: false, isRemote: true,
                        ahead: 0, behind: 0, date: p[3], subject: p[4]
                    )
                    order.append(name)
                }
            }
        }

        branchInfos = order.compactMap { map[$0] }
        branches = branchInfos.filter(\.isLocal).map(\.name)
    }

    private func parseTrack(_ s: String) -> (Int, Int) {
        var ahead = 0, behind = 0
        for raw in s.split(separator: ",") {
            let part = String(raw).trimmed
            if part.hasPrefix("ahead ") { ahead = Int(part.dropFirst(6)) ?? 0 }
            else if part.hasPrefix("behind ") { behind = Int(part.dropFirst(7)) ?? 0 }
        }
        return (ahead, behind)
    }

    func defaultTag(for name: String) -> String {
        let n = name.trimmed
        return (n.first?.isNumber ?? false) ? "v\(n)" : n
    }

    func switchBranch(_ name: String) async {
        guard repoURL != nil, name != branch else { return }
        busy = "Switching…"; defer { busy = nil }
        // Also works for GitHub-only branches: git creates a local tracking branch.
        let r = await sh("git checkout \(q(name))")
        if r.status != 0 { showLog = true }
        await reload()
    }

    /// Creates a branch (e.g. "1.4") from `start` (blank = current commit),
    /// optionally tags it and pushes it, optionally switches to it.
    @discardableResult
    func createBranch(name: String, from start: String, switchTo: Bool, tag: Bool, publish: Bool) async -> Bool {
        guard repoURL != nil else { return false }
        let n = name.trimmed
        guard !n.isEmpty else { return false }

        let check = await git("check-ref-format --branch \(q(n))")
        guard check.status == 0 else {
            showLog = true
            append("Invalid branch name: \(n)\n")
            return false
        }

        let base = start.trimmed.isEmpty ? "HEAD" : start.trimmed
        let t = defaultTag(for: n)
        busy = "Creating \(n)…"; showLog = true; defer { busy = nil }

        var cmd = switchTo ? "git checkout -b \(q(n)) \(q(base))" : "git branch \(q(n)) \(q(base))"
        if tag { cmd += " && git tag \(q(t)) \(q(n))" }
        if publish {
            cmd += " && git push -u origin \(q(n))"
            if tag { cmd += " && git push origin \(q(t))" }
        }

        let r = await shGit(cmd)
        await reload()
        return r.status == 0
    }

    /// Tags the current commit, optionally pushing the tag.
    @discardableResult
    func tagHead(_ tag: String, push: Bool) async -> Bool {
        guard repoURL != nil else { return false }
        let t = tag.trimmed
        guard !t.isEmpty else { return false }

        let check = await git("check-ref-format \(q("refs/tags/" + t))")
        guard check.status == 0 else {
            showLog = true
            append("Invalid tag name: \(t)\n")
            return false
        }

        busy = "Tagging…"; showLog = true; defer { busy = nil }
        var cmd = "git tag \(q(t))"
        if push { cmd += " && git push origin \(q(t))" }
        let r = await shGit(cmd)
        await reload()
        return r.status == 0
    }

    /// Merges another branch into the current one. On conflicts the merge is aborted.
    func merge(_ b: BranchInfo) async {
        guard repoURL != nil, !b.isCurrent else { return }
        let ref = b.isLocal ? b.name : "origin/\(b.name)"
        busy = "Merging…"; showLog = true; defer { busy = nil }

        let r = await sh("git merge --no-edit \(q(ref))")
        if r.status != 0 {
            let out = r.output.lowercased()
            if out.contains("conflict") || out.contains("automatic merge failed") {
                _ = await sh("git merge --abort")
                append("\n↳ Merge hit conflicts and was aborted. Resolve them in Xcode, then try again.\n")
            }
        }
        await reload()
    }

    func deleteBranch(_ b: BranchInfo, force: Bool, remote: Bool) async {
        guard repoURL != nil, !b.isCurrent else { return }
        busy = "Deleting \(b.name)…"; showLog = true; defer { busy = nil }

        if b.isLocal {
            let r = await sh("git branch \(force ? "-D" : "-d") \(q(b.name))")
            if r.status != 0 {
                append("\n↳ Not deleted. Use Force Delete if you're sure.\n")
                await reload()
                return
            }
        }
        if remote && b.isRemote {
            _ = await shGit("git push origin --delete \(q(b.name))")
        }
        await reload()
    }

    // MARK: Commit

    func commit() async {
        guard repoURL != nil else { return }
        let title = summary.trimmed
        guard !title.isEmpty else { return }
        let selected = files.filter { !unchecked.contains($0.path) }
        guard !selected.isEmpty else { return }

        busy = "Committing…"; defer { busy = nil }
        var paths: [String] = []
        for f in selected {
            paths.append(q(f.path))
            if let o = f.oldPath { paths.append(q(o)) }
        }
        var cmd = "git reset -q; git add -A -- \(paths.joined(separator: " ")) && git commit -m \(q(title))"
        let body = details.trimmed
        if !body.isEmpty { cmd += " -m \(q(body))" }

        let r = await sh(cmd)
        if r.status == 0 {
            lastCommit = UndoInfo(summary: title, details: body)
            summary = ""; details = ""; unchecked = []
        } else {
            showLog = true
        }
        await reload()
    }

    func undoCommit() async {
        guard let u = lastCommit else { return }
        busy = "Undoing…"; defer { busy = nil }
        let r = await sh("git reset -q HEAD~1")
        if r.status == 0 {
            summary = u.summary; details = u.details; lastCommit = nil
        } else {
            showLog = true
        }
        await reload()
    }

    // MARK: Apple Intelligence

    func generateCommit() async {
        guard let repoURL else { return }
        switch SystemLanguageModel.default.availability {
        case .available: break
        case .unavailable(let reason):
            showLog = true
            append("Apple Intelligence unavailable: \(reason)\n")
            return
        }

        let selected = files.filter { !unchecked.contains($0.path) }
        guard !selected.isEmpty else { return }

        generating = true; defer { generating = false }

        let noisy: (String) -> Bool = { p in
            p.hasSuffix(".pbxproj") || p.hasSuffix(".resolved") || p.hasSuffix(".lock") || p.contains(".xcassets/")
        }
        let fileList = selected.map { "\($0.code) \($0.path)" }.joined(separator: "\n")

        var diff = ""
        let tracked = selected.filter { $0.code != "?" && !noisy($0.path) }
        if !tracked.isEmpty {
            let args = tracked.map { q($0.path) }.joined(separator: " ")
            diff = await git("diff HEAD -U1 -- \(args)").output
        }
        for f in selected where f.code == "?" && !noisy(f.path) {
            guard diff.count < 6000,
                  let text = try? String(contentsOf: repoURL.appendingPathComponent(f.path), encoding: .utf8)
            else { continue }
            diff += "\n+++ new file: \(f.path)\n" + String(text.prefix(800))
        }

        // The on-device model has a small context window, so trim.
        let prompt = """
        Write a git commit message for these changes.

        Files changed:
        \(String(fileList.prefix(1500)))

        Diff:
        \(String(diff.prefix(6000)))
        """

        do {
            let session = LanguageModelSession(
                instructions: "You write concise, accurate git commit messages. Describe only what the changes show."
            )
            let r = try await session.respond(to: prompt, generating: GeneratedCommit.self)
            summary = r.content.summary
            details = r.content.details
        } catch {
            showLog = true
            append("Apple Intelligence error: \(error.localizedDescription)\n")
        }
    }

    // MARK: Suggestions (No local changes screen)

    func openInXcode() {
        guard let repoURL else { return }
        let target = projectPath.map { URL(fileURLWithPath: $0) } ?? repoURL
        if let xcode = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.dt.Xcode") {
            NSWorkspace.shared.open([target], withApplicationAt: xcode, configuration: NSWorkspace.OpenConfiguration())
        } else {
            NSWorkspace.shared.open(target)
        }
    }

    func showInFinder() {
        guard let repoURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([repoURL])
    }

    func openOnGitHub() async {
        let r = await git("remote get-url origin")
        guard r.status == 0 else { return }
        var s = r.output.trimmed
        if s.hasPrefix("git@github.com:") { s = "https://github.com/" + s.dropFirst("git@github.com:".count) }
        if s.hasSuffix(".git") { s.removeLast(4) }
        if let u = URL(string: s) { NSWorkspace.shared.open(u) }
    }

    // MARK: Upload to App Store Connect

    func persistUploadSettings() {
        let d = UserDefaults.standard
        d.set(uploadAuth.rawValue, forKey: "uploadAuth")
        d.set(uploadPlatform.rawValue, forKey: "uploadPlatform")
        d.set(apiKeyPath, forKey: "apiKeyPath")
        d.set(issuerID.trimmed, forKey: "issuerID")
        d.set(appleID.trimmed, forKey: "appleID")
        d.set(ascProvider.trimmed, forKey: "ascProvider")
        d.set(uploadAfterBuild, forKey: "uploadAfterBuild")
    }

    func chooseUploadFile() {
        let p = NSOpenPanel()
        p.canChooseFiles = true
        p.canChooseDirectories = false
        p.allowsMultipleSelection = false
        p.message = "Select an .ipa (or .pkg for macOS)"
        p.prompt = "Choose"
        if p.runModal() == .OK, let u = p.url { setUploadFile(u) }
    }

    func setUploadFile(_ url: URL?) {
        guard let url else { return }
        let ext = url.pathExtension.lowercased()
        guard ["ipa", "pkg"].contains(ext) else {
            showLog = true
            append("Choose an .ipa or .pkg file.\n")
            return
        }
        uploadFile = url
        if ext == "pkg" { uploadPlatform = .macos }
        else if uploadPlatform == .macos { uploadPlatform = .ios }
    }

    func chooseAPIKey() {
        let p = NSOpenPanel()
        p.canChooseFiles = true
        p.canChooseDirectories = false
        p.allowsMultipleSelection = false
        p.message = "Select your AuthKey_XXXXXXXXXX.p8 file"
        p.prompt = "Choose Key"
        p.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
        if p.runModal() == .OK, let u = p.url {
            apiKeyPath = u.path
            persistUploadSettings()
        }
    }

    /// Validates or uploads `uploadFile` with altool. A password typed in the sheet wins over the Keychain one.
    func upload(validateOnly: Bool, password: String = "") async {
        guard let file = uploadFile else {
            showLog = true
            append("Choose a build to upload first.\n")
            return
        }
        persistUploadSettings()

        var env: [String: String] = [:]
        var auth = ""

        switch uploadAuth {
        case .apiKey:
            guard let keyID = apiKeyID else {
                showLog = true
                append("Choose your API key. The file must be named AuthKey_<KeyID>.p8.\n")
                return
            }
            env["API_PRIVATE_KEYS_DIR"] = (apiKeyPath as NSString).deletingLastPathComponent
            auth = "--apiKey \(q(keyID))"
            let issuer = issuerID.trimmed
            if !issuer.isEmpty { auth += " --apiIssuer \(q(issuer))" }

        case .appleID:
            let user = appleID.trimmed
            let pw = password.isEmpty ? (KeychainStore.load(account: user) ?? "") : password
            guard !user.isEmpty, !pw.isEmpty else {
                showLog = true
                append("Enter your Apple ID and an app-specific password.\n")
                return
            }
            env["SHOQUIZ_ASC_PASSWORD"] = pw
            auth = "-u \(q(user)) -p @env:SHOQUIZ_ASC_PASSWORD"
            let provider = ascProvider.trimmed
            if !provider.isEmpty { auth += " --asc-provider \(q(provider))" }
        }

        let verb = validateOnly ? "--validate-app" : "--upload-app"
        let cmd = "xcrun altool \(verb) -f \(q(file.path)) --type \(uploadPlatform.rawValue) \(auth)"

        busy = validateOnly ? "Validating…" : "Uploading…"
        showLog = true
        defer { busy = nil }
        append("$ \(cmd)\n")

        let r = await Shell.run(cmd, in: file.deletingLastPathComponent(), environment: env) { [weak self] s in
            Task { @MainActor in self?.append(s) }
        }

        if r.status == 0 {
            append(validateOnly
                   ? "✅ Validation passed\n"
                   : "✅ Uploaded. It can take a few minutes to show up in App Store Connect and TestFlight.\n")
        } else {
            append("❌ \(validateOnly ? "Validation" : "Upload") failed (exit \(r.status))\n")
        }
    }

    // MARK: Builds

    func build(_ kind: BuildKind) async {
        guard repoURL != nil, !projectArg.isEmpty, !scheme.isEmpty else {
            showLog = true
            append("Choose an Xcode project and scheme in the Build popover first.\n"); return
        }
        persistBuildSettings()
        busy = "Building \(kind.rawValue)…"; showLog = true; defer { busy = nil }

        let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"
        let outDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Git-Y Builds/\(scheme)-\(f.string(from: Date()))")
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

        let archive = outDir.appendingPathComponent("\(scheme).xcarchive")
        let team = teamID.isEmpty ? "" : "DEVELOPMENT_TEAM=\(q(teamID))"
        let base = "xcodebuild -quiet \(projectArg) -scheme \(q(scheme)) -configuration Release -destination 'generic/platform=iOS' -archivePath \(q(archive.path))"

        switch kind {
        case .xcarchive:
            let r = await sh("\(base) -allowProvisioningUpdates \(team) archive")
            done(r, reveal: archive)

        case .ipa:
            let r1 = await sh("\(base) -allowProvisioningUpdates \(team) archive")
            guard r1.status == 0 else { done(r1, reveal: nil); return }

            let plist = outDir.appendingPathComponent("ExportOptions.plist")
            let xml = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0"><dict>
            <key>method</key><string>\(exportMethod.rawValue)</string>
            \(teamID.isEmpty ? "" : "<key>teamID</key><string>\(teamID)</string>")
            <key>signingStyle</key><string>automatic</string>
            <key>stripSwiftSymbols</key><true/>
            </dict></plist>
            """
            try? xml.write(to: plist, atomically: true, encoding: .utf8)

            let exportDir = outDir.appendingPathComponent("export")
            let r2 = await sh("xcodebuild -exportArchive -archivePath \(q(archive.path)) -exportPath \(q(exportDir.path)) -exportOptionsPlist \(q(plist.path)) -allowProvisioningUpdates")
            let ipa = (try? FileManager.default.contentsOfDirectory(at: exportDir, includingPropertiesForKeys: nil))?
                .first { $0.pathExtension == "ipa" }

            if r2.status == 0, let ipa {
                lastIPA = ipa
                uploadFile = ipa
                uploadPlatform = .ios
                if uploadAfterBuild {
                    if exportMethod == .appStoreConnect {
                        append("✅ IPA exported\n")
                        await upload(validateOnly: false)
                    } else {
                        done(r2, reveal: ipa)
                        append("Upload skipped: set IPA export to App Store Connect.\n")
                    }
                } else {
                    done(r2, reveal: ipa)
                }
            } else {
                done(r2, reveal: ipa ?? exportDir)
            }

        case .tipa:
            let r1 = await sh("\(base) CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY='' archive")
            guard r1.status == 0 else { done(r1, reveal: nil); return }

            let work = outDir.appendingPathComponent("work")
            let tipa = outDir.appendingPathComponent("\(scheme).tipa")
            let r2 = await sh("""
            rm -rf \(q(work.path)) && mkdir -p \(q(work.path))/Payload \
            && cp -R \(q(archive.path))/Products/Applications/*.app \(q(work.path))/Payload/ \
            && cd \(q(work.path)) && zip -qry \(q(tipa.path)) Payload \
            && rm -rf \(q(work.path))
            """)
            done(r2, reveal: tipa)
        }
    }

    private func done(_ r: ShellResult, reveal: URL?) {
        if r.status == 0 {
            append("✅ Done\n")
            if let reveal { NSWorkspace.shared.activateFileViewerSelecting([reveal]) }
        } else {
            append("❌ Failed (exit \(r.status))\n")
        }
    }
}
