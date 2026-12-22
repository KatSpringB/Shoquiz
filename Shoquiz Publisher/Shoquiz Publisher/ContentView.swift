//
//  ContentView.swift
//  Git-Y
//
//  Created by kat on 11/25/26.
//

import SwiftUI
import AppKit

enum SidebarTab { case changes, history }

struct ContentView: View {
    @State private var model = PublisherModel()
    @State private var tab: SidebarTab = .changes
    @State private var showBuild = false
    @State private var showBranches = false
    @State private var showUpload = false
    @State private var copiedHash = false
    @State private var showQuizEditor = false

    var body: some View {
        HStack(spacing: 12) {
            sidebar.frame(width: 330)
            VStack(spacing: 12) {
                mainPane
                if model.showLog { logPanel }
            }
        }
        .padding([.horizontal, .bottom], 12)
        .frame(minWidth: 1040, minHeight: 640)
        .containerBackground(.ultraThinMaterial, for: .window)
        .toolbar(id: "repositoryToolbar") {
            ToolbarItem(id: "repository", placement: .navigation) {
                repoMenu
            }

            ToolbarItem(id: "branch", placement: .navigation) {
                branchMenu
            }

            ToolbarItem(id: "sync", placement: .navigation) {
                syncButton
            }

            ToolbarItem(id: "syncMenu", placement: .navigation) {
                syncMenu
            }

            ToolbarItem(id: "build", placement: .primaryAction) {
                Button {
                    showBuild.toggle()
                } label: {
                    Label("Build", systemImage: "hammer")
                }
                .popover(isPresented: $showBuild, arrowEdge: .bottom) {
                    buildPopover
                }
            }

            ToolbarItem(id: "upload", placement: .primaryAction) {
                Button {
                    showUpload = true
                } label: {
                    Label("Upload", systemImage: "icloud.and.arrow.up")
                }
            }

            ToolbarItem(id: "output", placement: .primaryAction) {
                Button {
                    model.showLog.toggle()
                } label: {
                    Label("Output", systemImage: "terminal")
                }
            }

            ToolbarItem(id: "quizzes", placement: .primaryAction) {
                if model.hasQuizIndex {
                    Button {
                        showQuizEditor = true
                    } label: {
                        Label("Quizzes", systemImage: "list.bullet.rectangle")
                    }
                }
            }
        }
        .toolbarRole(.editor)
        .sheet(isPresented: $showBranches) {
            BranchManagerView(model: model)
        }
        .sheet(isPresented: $showUpload) {
            UploadView(model: model)
        }
        .sheet(isPresented: $showQuizEditor) {
            if let url = model.quizIndexURL {
                QuizIndexEditorView(url: url) {
                    model.refreshQuizIndex()
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await model.reload() }
        }
    }

    // MARK: Toolbar

    private func toolbarLabel(icon: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.title3)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text(subtitle).font(.callout.weight(.semibold)).lineLimit(1)
            }
        }
        .padding(.horizontal, 4)
    }

    private var repoMenu: some View {
        Menu {
            ForEach(model.recentRepos, id: \.self) { path in
                Button((path as NSString).lastPathComponent) {
                    model.setRepo(URL(fileURLWithPath: path))
                }
            }
            Divider()
            Button("Add Local Repository…") { model.addRepo() }
        } label: {
            toolbarLabel(icon: "folder", title: "Current Repository",
                         subtitle: model.repoURL?.lastPathComponent ?? "None")
        }
    }

    private var branchMenu: some View {
        Menu {
            ForEach(model.branches, id: \.self) { b in
                Button {
                    Task { await model.switchBranch(b) }
                } label: {
                    if b == model.branch { Label(b, systemImage: "checkmark") } else { Text(b) }
                }
            }
            Divider()
            Button("Manage Branches…") { showBranches = true }
                .keyboardShortcut("b", modifiers: [.command, .shift])
        } label: {
            toolbarLabel(icon: "arrow.triangle.branch", title: "Current Branch",
                         subtitle: model.branch.isEmpty ? "—" : model.branch)
        }
        .disabled(model.repoURL == nil)
    }

    private var syncButton: some View {
        Button { Task { await model.sync() } } label: {
            HStack(spacing: 8) {
                if model.busy != nil {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: model.syncIcon).font(.title3)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(model.busy ?? model.syncTitle).font(.callout.weight(.semibold))
                    Text(model.syncSubtitle).font(.caption).foregroundStyle(.secondary)
                }
                if model.ahead > 0 { badge("\(model.ahead)↑") }
                if model.behind > 0 { badge("\(model.behind)↓") }
            }
            .padding(.horizontal, 4)
        }
        .disabled(model.repoURL == nil || model.busy != nil)
    }

    private func badge(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(.quaternary, in: .capsule)
    }

    private var syncMenu: some View {
        Menu {
            Button("Fetch origin") { Task { await model.fetch() } }
            Button("Pull origin") { Task { await model.pull() } }
            Button("Push origin") { Task { await model.push() } }
        } label: {
            Image(systemName: "chevron.down")
        }
        .disabled(model.repoURL == nil || model.busy != nil)
    }

    private var buildPopover: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Build").font(.headline)

            HStack(spacing: 10) {
                Button { model.chooseProject() } label: {
                    Label("Choose Project…", systemImage: "hammer.circle")
                }
                .buttonStyle(.glass)
                .disabled(model.repoURL == nil)

                VStack(alignment: .leading, spacing: 0) {
                    Text(model.projectName).font(.callout.weight(.semibold)).lineLimit(1)
                    if let p = model.projectPath {
                        Text((p as NSString).deletingLastPathComponent)
                            .font(.caption2).foregroundStyle(.secondary)
                            .lineLimit(1).truncationMode(.head)
                    }
                }
            }

            if model.schemes.isEmpty {
                TextField("Scheme", text: $model.scheme)
            } else {
                Picker("Scheme", selection: $model.scheme) {
                    ForEach(model.schemes, id: \.self) { Text($0).tag($0) }
                }
            }

            TextField("Team ID (optional)", text: $model.teamID)

            Picker("IPA export", selection: $model.exportMethod) {
                ForEach(ExportMethod.allCases) { Text($0.label).tag($0) }
            }

            Toggle("Upload to App Store Connect after IPA build", isOn: $model.uploadAfterBuild)
                .toggleStyle(.checkbox)
                .onChange(of: model.uploadAfterBuild) { model.persistUploadSettings() }

            if model.uploadAfterBuild && model.exportMethod != .appStoreConnect {
                Text("Set IPA export to App Store Connect for this to run.")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            Divider()

            HStack(spacing: 8) {
                buildButton("xcarchive", "archivebox", .xcarchive)
                buildButton("IPA", "document.fill", .ipa)
                buildButton("TIPA", "lock", .tipa)
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(16)
        .frame(width: 360)
    }

    private func buildButton(_ title: String, _ icon: String, _ kind: BuildKind) -> some View {
        Button {
            showBuild = false
            Task { await model.build(kind) }
        } label: {
            Label(title, systemImage: icon)
        }
        .buttonStyle(.glass)
        .disabled(model.busy != nil || model.repoURL == nil || model.projectPath == nil)
    }

    // MARK: Sidebar

    private var sidebar: some View {
        VStack(spacing: 0) {
            GlassPicker(
                selection: $tab,
                items: [
                    (SidebarTab.changes, model.files.isEmpty ? "Changes" : "Changes (\(model.files.count))"),
                    (SidebarTab.history, "History")
                ]
            )
            .padding(12)
            .onChange(of: tab) {
                if tab == .history {
                    Task {
                        await model.refreshHistory()
                        await model.loadCommitDiff()
                    }
                }
            }

            if tab == .changes {
                changesList
                commitBox
            } else {
                historyList
            }
        }
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    private var allChecked: Binding<Bool> {
        Binding(
            get: { model.unchecked.isEmpty && !model.files.isEmpty },
            set: { on in model.unchecked = on ? [] : Set(model.files.map(\.path)) }
        )
    }

    private func checkedBinding(_ f: ChangedFile) -> Binding<Bool> {
        Binding(
            get: { !model.unchecked.contains(f.path) },
            set: { on in
                if on { model.unchecked.remove(f.path) } else { model.unchecked.insert(f.path) }
            }
        )
    }

    private var changesList: some View {
        VStack(spacing: 0) {
            HStack {
                Toggle(isOn: allChecked) {
                    Text("\(model.files.count) changed file\(model.files.count == 1 ? "" : "s")")
                        .font(.callout)
                }
                .toggleStyle(.checkbox)
                Spacer()
            }
            .padding(.horizontal, 14).padding(.vertical, 6)
            Divider()
            List(selection: $model.selectedFile) {
                ForEach(model.files) { f in fileRow(f) }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .onChange(of: model.selectedFile) { Task { await model.loadDiff() } }
        }
    }

    private func fileRow(_ f: ChangedFile) -> some View {
        HStack(spacing: 8) {
            Toggle("", isOn: checkedBinding(f)).toggleStyle(.checkbox).labelsHidden()
            VStack(alignment: .leading, spacing: 0) {
                Text(f.name).lineLimit(1)
                if !f.folder.isEmpty {
                    Text(f.folder).font(.caption2).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.head)
                }
            }
            Spacer(minLength: 4)
            StatusBadge(code: f.code)
        }
    }

    private var commitBox: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Avatar(size: 32)
                TextField("Summary (required)", text: $model.summary)
                    .textFieldStyle(.plain)
                    .padding(8)
                    .glassEffect(.regular, in: .rect(cornerRadius: 10))
            }

            TextEditor(text: $model.details)
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 6).padding(.top, 6).padding(.bottom, 34)
                .frame(height: 140)
                .background(.black.opacity(0.08), in: .rect(cornerRadius: 12))
                .overlay(alignment: .topLeading) {
                    if model.details.isEmpty {
                        Text("Description")
                            .foregroundStyle(.secondary)
                            .padding(.leading, 12).padding(.top, 8)
                            .allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    Button {
                        Task { await model.generateCommit() }
                    } label: {
                        if model.generating {
                            ProgressView().controlSize(.small)
                        } else {
                            Label("Generate", systemImage: "apple.intelligence")
                        }
                    }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                    .disabled(model.generating || model.busy != nil || model.files.isEmpty)
                    .help("Write a commit message with Apple Intelligence")
                    .padding(6)
                }

            Button {
                Task { await model.commit() }
            } label: {
                Text("Commit to **\(model.branch.isEmpty ? "branch" : model.branch)**")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .disabled(
                model.summary.trimmed.isEmpty
                || model.files.allSatisfy { model.unchecked.contains($0.path) }
                || model.busy != nil
            )

            if let u = model.lastCommit, model.ahead > 0 || !model.hasUpstream {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Committed just now").font(.caption).foregroundStyle(.secondary)
                        Text(u.summary).font(.callout).lineLimit(1)
                    }
                    Spacer()
                    Button("Undo") { Task { await model.undoCommit() } }
                        .buttonStyle(.glass).controlSize(.small)
                }
                .padding(.top, 4)
            }
        }
        .padding(12)
    }

    // MARK: History

    private var historyList: some View {
        List(model.commits, selection: $model.selectedCommit) { c in
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(c.subject)
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if model.unpushed.contains(c.id) {
                        Image(systemName: "arrow.up")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(.quaternary, in: .capsule)
                    }
                }
                HStack(spacing: 6) {
                    Avatar(size: 16)
                    Text("\(c.author) • \(c.date)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.vertical, 3)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .onChange(of: model.selectedCommit) { Task { await model.loadCommitDiff() } }
    }

    private var historyPane: some View {
        VStack(spacing: 0) {
            commitHeader
            Divider()
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    Text("\(model.commitFiles.count) changed file\(model.commitFiles.count == 1 ? "" : "s")")
                        .font(.callout.weight(.medium))
                        .frame(maxWidth: .infinity)
                        .padding(10)
                    Divider()
                    List(model.commitFiles, selection: $model.selectedCommitFile) { f in
                        HStack(spacing: 6) {
                            PathLabel(path: f.path).font(.callout)
                            Spacer(minLength: 4)
                            StatusBadge(code: f.status)
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
                .frame(width: 300)
                Divider()
                FileDiffView(file: model.selectedCommitDiff)
            }
        }
    }

    private var commitHeader: some View {
        let added = model.commitFiles.reduce(0) { $0 + $1.added }
        let removed = model.commitFiles.reduce(0) { $0 + $1.removed }

        return HStack(alignment: .top) {
            if let d = model.commitDetail {
                VStack(alignment: .leading, spacing: 6) {
                    Text(d.subject)
                        .font(.title3.weight(.semibold))
                        .lineLimit(2)
                    if !d.body.isEmpty {
                        Text(d.body)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(4)
                    }
                    HStack(spacing: 8) {
                        Avatar(size: 18)
                        Text(d.author).font(.callout)
                        CommitGlyph()
                        Text(d.shortHash).font(.system(.callout, design: .monospaced))
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(d.hash, forType: .string)
                            copiedHash = true
                            Task {
                                try? await Task.sleep(for: .seconds(1.5))
                                copiedHash = false
                            }
                        } label: {
                            Image(systemName: copiedHash ? "checkmark" : "doc.on.doc")
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .help("Copy full commit hash")
                    }
                }
                Spacer()
                HStack(spacing: 8) {
                    Text("+\(added)").foregroundStyle(.green)
                    Text("−\(removed)").foregroundStyle(.red)
                }
                .font(.system(.callout, design: .monospaced))
            } else {
                Text("No commit selected").foregroundStyle(.secondary)
                Spacer()
            }
        }
        .padding(14)
    }

    // MARK: Main pane

    private var mainPane: some View {
        Group {
            if tab == .history {
                historyPane
            } else if model.repoURL == nil {
                welcome
            } else if model.files.isEmpty {
                noChanges
            } else {
                FileDiffView(file: model.changesDiff)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }

    private var welcome: some View {
        VStack(spacing: 14) {
            Image(systemName: "folder.badge.plus").font(.system(size: 44)).foregroundStyle(.secondary)
            Text("Add a repository").font(.title2.weight(.semibold))
            Button("Add Local Repository…") { model.addRepo() }
                .buttonStyle(.glassProminent).controlSize(.large)
        }
    }

    private var noChanges: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("No local changes").font(.system(size: 34, weight: .semibold))
                Text("There are no uncommitted changes in this repository. Here are some friendly suggestions for what to do next.")
                    .foregroundStyle(.secondary)

                if model.syncAction != .fetch {
                    suggestion(
                        title: model.syncAction == .pull ? "Pull commits from the origin remote"
                             : model.syncAction == .publish ? "Publish this branch to GitHub"
                             : "Push commits to the origin remote",
                        detail: model.syncAction == .push
                            ? "You have \(model.ahead) local commit\(model.ahead == 1 ? "" : "s") waiting to be pushed to GitHub."
                            : model.syncAction == .pull
                            ? "There are \(model.behind) new commit\(model.behind == 1 ? "" : "s") on GitHub."
                            : "This branch hasn't been pushed yet.",
                        button: model.syncTitle,
                        prominent: true
                    ) { Task { await model.sync() } }
                }

                suggestion(title: "Open the repository in Xcode",
                           detail: "Opens the project or workspace.",
                           button: "Open in Xcode") { model.openInXcode() }
                if model.hasQuizIndex {
                    suggestion(title: "Edit the quiz list",
                               detail: "Edit public/quizzes/index.json: names, colors and symbols.",
                               button: "Edit Quizzes") { showQuizEditor = true }
                }
                suggestion(title: "Upload a build to App Store Connect",
                           detail: "Validate and upload an IPA, like Transporter.",
                           button: "Upload Build") { showUpload = true }
                suggestion(title: "Manage branches and releases",
                           detail: "Cut a version branch, switch between versions, tag, merge.",
                           button: "Manage Branches") { showBranches = true }
                suggestion(title: "View the files of your repository in Finder",
                           detail: "Reveals the repo folder.",
                           button: "Show in Finder") { model.showInFinder() }
                suggestion(title: "Open the repository page on GitHub in your browser",
                           detail: "Uses the origin remote.",
                           button: "View on GitHub") { Task { await model.openOnGitHub() } }
            }
            .padding(32)
        }
    }

    private func suggestion(
        title: String, detail: String, button: String, prominent: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            if prominent {
                Button(button, action: action).buttonStyle(.glassProminent)
            } else {
                Button(button, action: action).buttonStyle(.glass)
            }
        }
        .padding(16)
        .glassEffect(prominent ? .regular.tint(.blue.opacity(0.3)) : .regular,
                     in: .rect(cornerRadius: 16))
    }

    // MARK: Output

    private var logPanel: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: model.log.isEmpty ? "Output will appear here." : model.log)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(model.log.isEmpty ? .secondary : .primary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Color.clear.frame(height: 1).id("end")
                }
                .padding(14)
            }
            .onChange(of: model.log) { proxy.scrollTo("end", anchor: .bottom) }
        }
        .frame(height: 200)
        .overlay(alignment: .topTrailing) {
            Button("Clear") { model.log = "" }
                .buttonStyle(.glass).controlSize(.small).padding(8)
        }
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
    }
}
