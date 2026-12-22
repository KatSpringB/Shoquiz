//
//  MacUI.swift
//  MacUI
//
//  Created by kat on 10/11/26.
//


import SwiftUI
import Combine
import UniformTypeIdentifiers

enum MacWindowSizingBridge {
    static func apply() {
#if targetEnvironment(macCatalyst)
        MacWindowSizing.apply(minimum: CGSize(width: 640, height: 520))
#endif
    }
}

// Runs A/B + analytics startup exactly once, no matter how many windows open.
enum AppBootstrap {
    private static var done = false
    static func once() {
        guard !done else { return }
        done = true
        ABManager.shared.bootstrap()
        Analytics.shared.start()
    }
}

#if targetEnvironment(macCatalyst)

extension Notification.Name {
    static let macOpenQuizPanel = Notification.Name("macOpenQuizPanel")
}

enum MacQuizTypes {
    static let extensions = ["shoquizn", "shoquiz", "shoquizstudent", "shoquizstudentn", "shobun", "apkg"]
    static var all: [UTType] {
        extensions.compactMap { UTType(filenameExtension: $0) } + [.json]
    }
}

// MARK: - Save folder (user-picked, security-scoped)
// Chosen in SettingsView. Defaults to the sandbox container's Documents.
// Needs: App Sandbox, User Selected File (Read/Write), and
// com.apple.security.files.bookmarks.app-scope. No temporary exceptions.

enum MacSaveFolder {
    private static let key = "macSaveFolderBookmark"
    private static let nameKey = "macSaveFolderName"
    private static var accessed: URL?

    private static var defaultURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    /// Folder to save quizzes into.
    static var url: URL {
        if accessed == nil { startAccessing() }
        return accessed ?? defaultURL
    }

    static var isCustom: Bool { accessed != nil }

    static func startAccessing() {
        guard accessed == nil,
              let data = UserDefaults.standard.data(forKey: key) else { return }
        var stale = false
        guard let folder = try? URL(
            resolvingBookmarkData: data,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        ) else {
            reset()
            return
        }
        guard folder.startAccessingSecurityScopedResource() else { return }
        accessed = folder
        if stale { store(folder) }
    }

    /// Call with the URL returned by the folder picker.
    static func set(_ folder: URL) {
        accessed?.stopAccessingSecurityScopedResource()
        accessed = nil
        guard folder.startAccessingSecurityScopedResource() else { return }
        if store(folder) {
            accessed = folder
        } else {
            folder.stopAccessingSecurityScopedResource()
        }
    }

    static func reset() {
        accessed?.stopAccessingSecurityScopedResource()
        accessed = nil
        UserDefaults.standard.removeObject(forKey: key)
        UserDefaults.standard.removeObject(forKey: nameKey)
    }

    @discardableResult
    private static func store(_ folder: URL) -> Bool {
        guard let data = try? folder.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) else { return false }
        UserDefaults.standard.set(data, forKey: key)
        UserDefaults.standard.set(folder.lastPathComponent, forKey: nameKey)
        return true
    }
}

// MARK: - Quiz folder (a real Finder folder the user picks once)

enum MacLibraryFolder {
    private static let key = "macLibraryFolderBookmark"
    private static var accessed: URL?

    static var current: URL? { accessed }

    static func startAccessing() {
        guard let data = UserDefaults.standard.data(forKey: key) else { return }
        var stale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        ) else { return }
        if url.startAccessingSecurityScopedResource() { accessed = url }
        if stale { set(url) }
    }

    static func set(_ url: URL) {
        accessed?.stopAccessingSecurityScopedResource()
        guard url.startAccessingSecurityScopedResource(),
              let data = try? url.bookmarkData(
                options: [.withSecurityScope],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
              ) else { return }
        UserDefaults.standard.set(data, forKey: key)
        accessed = url
    }
}

enum MacWindowSizing {
    static func apply(minimum: CGSize) {
        for scene in UIApplication.shared.connectedScenes {
            (scene as? UIWindowScene)?.sizeRestrictions?.minimumSize = minimum
        }
    }
}

// MARK: - Recent quizzes

struct MacRecentQuiz: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var path: String
    var bookmark: Data
    var date: Date
}

final class MacRecentQuizzes: ObservableObject {
    static let shared = MacRecentQuizzes()
    private let key = "macRecentQuizzes"
    private let limit = 12

    @Published private(set) var items: [MacRecentQuiz] = []

    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([MacRecentQuiz].self, from: data) {
            items = decoded
        }
    }

    func add(_ url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }

        guard let data = try? url.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) else { return }

        let path = url.standardizedFileURL.path
        items.removeAll { $0.path == path }
        items.insert(
            MacRecentQuiz(
                name: url.deletingPathExtension().lastPathComponent,
                path: path,
                bookmark: data,
                date: Date()
            ),
            at: 0
        )
        if items.count > limit { items = Array(items.prefix(limit)) }
        save()
    }

    func remove(_ item: MacRecentQuiz) {
        items.removeAll { $0.id == item.id }
        save()
    }

    func clear() {
        items = []
        save()
    }

    /// Returns a usable URL, or nil (and drops the entry) if the file is gone.
    func resolve(_ item: MacRecentQuiz) -> URL? {
        var stale = false
        guard let url = try? URL(
            resolvingBookmarkData: item.bookmark,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        ) else {
            remove(item)
            return nil
        }
        _ = url.startAccessingSecurityScopedResource()
        guard FileManager.default.fileExists(atPath: url.path) else {
            remove(item)
            return nil
        }
        return url
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

// MARK: - Sidebar sections

enum MacSection: String, CaseIterable, Identifiable, Hashable {
    case home, maker, planner, teachMe, converter, webBuilder, classroom
    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Home"
        case .maker: "Quiz Maker"
        case .planner: "Planner"
        case .teachMe: "Teach Me"
        case .converter: "Converter"
        case .webBuilder: "ChromeBook Export"
        case .classroom: "Classroom"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house"
        case .maker: "hammer.fill"
        case .planner: "calendar"
        case .teachMe: "graduationcap.fill"
        case .converter: "doc.on.doc.fill"
        case .webBuilder: "play.laptopcomputer"
        case .classroom: "person.3.fill"
        }
    }
}


// MARK: - Settings window

@available(iOS 16.0, *)
struct MacSettingsWindow: View {
    @AppStorage("AB_showGearVariant") private var showGearVariant = false
    @AppStorage("AB_worksheetscanlibrary") private var worksheetscanlibrary = false
    @AppStorage("AB_refreshintoolbar") private var refreshintoolbar = false
    @AppStorage("AB_makerredesign") private var makerredesign = false

    var body: some View {
        SettingsView(
            showGearVariant: $showGearVariant,
            worksheetscanlibrary: $worksheetscanlibrary,
            refreshintoolbar: $refreshintoolbar,
            makerredesign: $makerredesign
        )
        .frame(minWidth: 480, minHeight: 560)
    }
}

// MARK: - Debug window

@available(iOS 16.0, *)
struct MacDebugWindow: View {
    var body: some View {
        NavigationStack {
            DebugMeEverythingView()
        }
        .frame(minWidth: 520, minHeight: 600)
    }
}

// MARK: - Menu bar

@available(iOS 16.0, *)
struct MacCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    @AppStorage("debugMeEverything") private var debugMeEverything = false

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Quiz") {
                NotificationCenter.default.post(
                    name: .shoquizSwitchTab, object: nil, userInfo: ["tab": "maker"]
                )
            }
            .keyboardShortcut("n")

            Button("Open Quiz…") {
                NotificationCenter.default.post(name: .macOpenQuizPanel, object: nil)
            }
            .keyboardShortcut("o")

            Button("Show Quizzes in Finder") {
                UIApplication.shared.open(ShoquizViewModel.docs)
            }
            .keyboardShortcut("o", modifiers: [.command, .shift])

            Divider()

            Button("Open Planner") {
                NotificationCenter.default.post(
                    name: .shoquizSwitchTab, object: nil, userInfo: ["tab": "planner"]
                )
            }
            .keyboardShortcut("p", modifiers: [.command, .shift])
        }

        // Shoquiz ▸ Settings… (⌘,)
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") {
                openWindow(id: "settings")
            }
            .keyboardShortcut(",")
        }

#if DEBUG
        CommandMenu("Debug") {
            if debugMeEverything {
                Button("Debug Me Everything") {
                    openWindow(id: "dme")
                }
                .keyboardShortcut("m", modifiers: [.command, .shift])

                Divider()
            }

            Button(debugMeEverything ? "Disable Debug Tools" : "Enable Debug Tools") {
                debugMeEverything.toggle()
            }
            .keyboardShortcut("m", modifiers: [.command, .option])
        }
#endif
    }
}

// MARK: - Main window

@available(iOS 16.0, *)
struct MacRootView: View {
    @ObservedObject var vm: ShoquizViewModel

    @AppStorage("libraryMode") private var libraryModeRaw = LibraryMode.normal.rawValue
    @AppStorage("displayName") private var myDisplayName = ""
    @AppStorage("AB_makerredesign") private var makerredesign = false
    @AppStorage("debugFakeMembership") private var debugFakeMembership = true
    @AppStorage("libraryBackground") private var libraryBackgroundRaw = "none"
    @ObservedObject private var store = StoreManager.shared
    
    private var libraryBackgroundActive: Bool {
        (store.isPlus || debugFakeMembership) &&
        libraryBackgroundRaw != LibraryBackgroundPreset.none.rawValue &&
        libraryBackgroundRaw != LibraryBackgroundPreset.stripes.rawValue
    }
    @Environment(\.openWindow) private var openWindow

    @State private var selection: MacSection? = .home
    @State private var showOpenPanel = false
    @State private var showFolderPanel = false

    private var mode: LibraryMode { LibraryMode(rawValue: libraryModeRaw) ?? .normal }

    // Opens a quiz in its own window and records it in Recents.
    private func openQuiz(_ url: URL) {
        MacRecentQuizzes.shared.add(url)
        openWindow(value: url)
    }

    private var sections: [MacSection] {
        var s: [MacSection] = [.home, .maker, .planner]
        if TeachMeSupport.isAvailable { s.append(.teachMe) }
        if mode == .teacher { s += [.converter, .webBuilder, .classroom] }
        return s
    }

    var body: some View {
        NavigationSplitView {
            List(sections, selection: $selection) { section in
                NavigationLink(value: section) {
                    Label(section.title, systemImage: section.symbol)
                }
            }
            .navigationTitle("Shoquiz")
            // Separate view from the other fileImporter on purpose:
            // two fileImporters on the same view means only one works.
            .fileImporter(isPresented: $showFolderPanel, allowedContentTypes: [.folder]) { result in
                if case .success(let url) = result { MacLibraryFolder.set(url) }
            }
        } detail: {
            detail
        }
        .fileImporter(
            isPresented: $showOpenPanel,
            allowedContentTypes: MacQuizTypes.all,
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                urls.forEach { openQuiz($0) }
            }
        }
        .onOpenURL { url in
            if url.isFileURL {
                openQuiz(url)
            } else if url.scheme == "shoquiz", url.host == "openQuiz",
                      let name = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                        .queryItems?.first(where: { $0.name == "file" })?.value {
                openQuiz(ShoquizViewModel.docs.appendingPathComponent(name))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .macOpenQuizPanel)) { _ in
            showOpenPanel = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .shoquizSwitchTab)) { note in
            switch note.userInfo?["tab"] as? String {
            case "maker": selection = .maker
            case "planner": selection = .planner
            default: break
            }
        }
        .onChange(of: libraryModeRaw) { _ in
            if let s = selection, !sections.contains(s) { selection = .home }
        }
        .onAppear {
            MacWindowSizing.apply(minimum: CGSize(width: 640, height: 520))
            MacSaveFolder.startAccessing()
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch selection ?? .home {
        case .home:
            MacHomePane(
                openQuiz: { showOpenPanel = true },
                chooseFolder: { showFolderPanel = true },
                openFile: { openQuiz($0) }
            )
        case .maker:
                QuizMakerView(libraryBackgroundActive: libraryBackgroundActive)
            
        case .planner:
            // PlannerView has its own NavigationStack, so no wrapper here.
            PlannerView(vm: vm)
        case .teachMe:
            teachMeDetail
        case .converter:
            ConverterView()
        case .webBuilder:
            WebBuilderView()
        case .classroom:
            MacClassroomPane(hostName: myDisplayName)
        }
    }

    @ViewBuilder
    private var teachMeDetail: some View {
        if #available(iOS 16.0, *), ShoquizAI.isAvailable {
            TeachMePane(userName: myDisplayName)
        }
    }
}

// MARK: - Home (recent quizzes)

struct MacHomePane: View {
    let openQuiz: () -> Void
    let chooseFolder: () -> Void
    let openFile: (URL) -> Void

    @ObservedObject private var recents = MacRecentQuizzes.shared

    private var clearButton: some View {
        Button {
            recents.clear()
        } label: {
            Label("Clear", systemImage: "trash")
        }
    }

    private var finderButton: some View {
        Button {
            UIApplication.shared.open(ShoquizViewModel.docs)
        } label: {
            Label("Show in Finder", systemImage: "folder")
        }
    }

    private var folderButton: some View {
        Button(action: chooseFolder) {
            Label("Choose Quiz Folder…", systemImage: "folder.badge.gearshape")
        }
    }

    private var openButton: some View {
        Button(action: openQuiz) {
            Label("Open Quiz…", systemImage: "arrow.up.doc")
        }
    }

    @ToolbarContentBuilder
    private var toolbarClusters: some ToolbarContent {
     //   if !recents.items.isEmpty {
       //     ToolbarItemGroup(placement: .primaryAction) {
         //       clearButton
          //  }
       // }

     //   ToolbarItemGroup(placement: .primaryAction) {
       //     finderButton
         //   folderButton
       // }

        ToolbarItemGroup(placement: .primaryAction) {
            openButton
        }
    }

    @ToolbarContentBuilder
    private var toolbarLegacy: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            if !recents.items.isEmpty { clearButton }
            finderButton
            folderButton
            openButton
        }
    }
    var body: some View {
        Group {
            if recents.items.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 56))
                        .foregroundStyle(.secondary)
                    Text("No recent quizzes")
                        .font(.title3.bold())
                    Text("Quizzes you open will show up here.")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(recents.items) { item in
                        Button {
                            if let url = recents.resolve(item) { openFile(url) }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "doc.text.fill")
                                    .font(.title2)
                                    .foregroundStyle(Color.accentColor)
                                    .frame(width: 32)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name).font(.headline)
                                    Text(item.date.formatted(.relative(presentation: .named)))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Remove from Recents") { recents.remove(item) }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("Recent")
        .toolbar {
            if #available(iOS 26.0, *) {
                toolbarClusters
            } else {
                toolbarLegacy
            }
        }
    }
}

// MARK: - Classroom (teacher)

struct MacClassroomPane: View {
    let hostName: String
    @State private var pick = false
    @State private var hostQuiz: LoadedQuiz?

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "person.3.fill")
                .font(.system(size: 56))
                .foregroundStyle(.secondary)
            Text("Classroom").font(.title.bold())
            Text("Pick a quiz to host. Students get an invite and accept to join.")
                .foregroundStyle(.secondary)
            Button("Choose Quiz to Host…") { pick = true }
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .fileImporter(isPresented: $pick, allowedContentTypes: MacQuizTypes.all) { result in
            guard case .success(let url) = result else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            if let q = try? ClassroomQuiz.load(url: url) { hostQuiz = q }
        }
        .sheet(isPresented: Binding(
            get: { hostQuiz != nil },
            set: { if !$0 { hostQuiz = nil } }
        )) {
            if let q = hostQuiz {
                ClassroomHostView(quiz: q, hostName: hostName)
            }
        }
    }
}

#endif
