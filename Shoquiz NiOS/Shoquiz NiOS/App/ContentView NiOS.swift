//
//  ContentView.swift
//  Shoquiz NiOS
//
//  Created by kat on 6/14/26.
//

import SwiftUI
import Foundation
import Combine
import UniformTypeIdentifiers
#if canImport(ZIPFoundation)
import ZIPFoundation
#endif
import UIKit
import SQLite3
import WidgetKit
import UserNotifications
import EventKit
import WebKit
import QuickLook
import ClassKit
#if canImport(FLEX)
import FLEX
#endif



// MARK: - Models

struct QuizResult: Identifiable, Codable {
    let id: UUID
    let question: String
    let userAnswer: String
    let correctAnswers: [String]
    let isCorrect: Bool
    let type: [String]

    init(
        id: UUID = UUID(),
        question: String,
        userAnswer: String,
        correctAnswers: [String],
        isCorrect: Bool,
        type: [String] = []
    ) {
        self.id = id
        self.question = question
        self.userAnswer = userAnswer
        self.correctAnswers = correctAnswers
        self.isCorrect = isCorrect
        self.type = type
    }
}

struct Trophy: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let color: Color
}

// MARK: - Identifiable URL wrapper (for sheet(item:) with plain URLs)

struct IdentifiableURL: Identifiable {
    let url: URL
    var id: String { url.path }
}

// MARK: - Library Mode (Simple / Normal / Projects)

enum LibraryMode: String, CaseIterable, Identifiable {
    case simple
    case normal
    case projects
    case clean
    case teacher


    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .simple: return "Simple"
        case .normal: return "Developer"
        case .projects: return "Normal"
        case .clean: return "Clean"
        case .teacher: return "Teacher"
        }
    }

    var subtitle: String {
        switch self {
        case .simple:
            return "Features larger buttons. Created to test on simple material for 6-8 year olds."
        case .normal:
            return "Developer Features. Why are you here."
        case .projects:
            return "Create quizzes and group them with Documents or Folders."
        case .teacher:
        return "Additional Teacher-Specific Features."
        case .clean:
            return "Removes certain things from the UI."
        }
    }

    var icon: String {
        switch self {
        case .simple: return "face.smiling.fill"
        case .normal: return "chevron.left.slash.chevron.right"
       // case .projects: return "square.stack.3d.up.fill"
        case .projects: return "folder.fill"
        case .teacher: return "person.fill"
        case .clean: return "bubbles.and.sparkles"
        }
    }
}

// MARK: - Projects

struct ProjectItemLink: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var urlString: String
}

struct ProjectMeta: Codable {
    var id: String
    var name: String
    var colorIndex: Int
    var symbolIndex: Int
    var links: [ProjectItemLink]
}

enum ProjectStore {

    static let folderName = "Projects"

    static var rootURL: URL {
        let url = ShoquizViewModel.docs.appendingPathComponent(folderName, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func allProjectFolders() -> [URL] {
        let items = (try? FileManager.default.contentsOfDirectory(
            at: rootURL,
            includingPropertiesForKeys: [.isDirectoryKey]
        )) ?? []

        return items.filter { url in
            (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
        }
        .sorted {
            meta(for: $0).name.localizedCaseInsensitiveCompare(meta(for: $1).name) == .orderedAscending
        }
    }

    static func metaURL(for folder: URL) -> URL {
        folder.appendingPathComponent("project.json")
    }

    static func meta(for folder: URL) -> ProjectMeta {
        if let data = try? Data(contentsOf: metaURL(for: folder)),
           let decoded = try? JSONDecoder().decode(ProjectMeta.self, from: data) {
            return decoded
        }

        let fresh = ProjectMeta(
            id: folder.lastPathComponent,
            name: folder.lastPathComponent,
            colorIndex: Int.random(in: 0..<12),
            symbolIndex: 0,
            links: []
        )
        save(fresh, to: folder)
        return fresh
    }

    static func save(_ meta: ProjectMeta, to folder: URL) {
        if let encoded = try? JSONEncoder().encode(meta) {
            try? encoded.write(to: metaURL(for: folder))
        }
    }

    @discardableResult
    static func createProject(named name: String) -> URL? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let folder = rootURL.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let meta = ProjectMeta(
            id: folder.lastPathComponent,
            name: trimmed,
            colorIndex: Int.random(in: 0..<12),
            symbolIndex: 0,
            links: []
        )
        save(meta, to: folder)
        return folder
    }

    static func deleteProject(_ folder: URL) {
        try? FileManager.default.removeItem(at: folder)
    }

    static func items(in folder: URL) -> [URL] {
        let items = (try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: nil
        )) ?? []

        return items
            .filter { $0.lastPathComponent != "project.json" }
            .sorted {
                $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending
            }
    }

    static func addFile(_ source: URL, to folder: URL) {
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }

        var destination = folder.appendingPathComponent(source.lastPathComponent)

        if FileManager.default.fileExists(atPath: destination.path) {
            let base = destination.deletingPathExtension().lastPathComponent
            let ext = destination.pathExtension
            destination = folder.appendingPathComponent("\(base)-\(Int(Date().timeIntervalSince1970)).\(ext)")
        }

        try? FileManager.default.copyItem(at: source, to: destination)
    }

    static func addLink(_ title: String, urlString: String, to folder: URL) {
        var current = meta(for: folder)
        current.links.append(ProjectItemLink(title: title, urlString: urlString))
        save(current, to: folder)
    }

    static func removeLink(_ link: ProjectItemLink, from folder: URL) {
        var current = meta(for: folder)
        current.links.removeAll { $0.id == link.id }
        save(current, to: folder)
    }

    static func removeFile(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }
}

// MARK: - Notifications

extension Notification.Name {
    static let shoquizOpenFile = Notification.Name("shoquizOpenFile")
}

// MARK: - Recently Deleted

struct DeletedFileInfo: Codable, Identifiable {
    var id: String { fileName }
    let fileName: String
    let originalName: String
    let deletedDate: Date
}

enum RecentlyDeletedStore {

    private static let folderName = "RecentlyDeleted"
    private static let metadataKey = "recentlyDeletedMetadata"
    private static let retentionDays = 30

    static var folderURL: URL {
        let url = ShoquizViewModel.docs.appendingPathComponent(folderName, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static var metadata: [DeletedFileInfo] {
        get {
            guard let data = UserDefaults.standard.data(forKey: metadataKey),
                  let decoded = try? JSONDecoder().decode([DeletedFileInfo].self, from: data)
            else { return [] }
            return decoded
        }
        set {
            if let encoded = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(encoded, forKey: metadataKey)
            }
        }
    }

    static func moveToTrash(_ url: URL) {
        purgeExpired()

        let originalName = url.lastPathComponent
        let trashName = "\(UUID().uuidString)-\(originalName)"
        let destination = folderURL.appendingPathComponent(trashName)

        do {
            try FileManager.default.moveItem(at: url, to: destination)

            var current = metadata
            current.append(
                DeletedFileInfo(fileName: trashName, originalName: originalName, deletedDate: Date())
            )
            metadata = current
        } catch {
            print("Failed to move file to Recently Deleted:", error)
        }
    }

    static func items() -> [DeletedFileInfo] {
        purgeExpired()
        return metadata.sorted { $0.deletedDate > $1.deletedDate }
    }

    static func restore(_ item: DeletedFileInfo) {
        let source = folderURL.appendingPathComponent(item.fileName)
        var destination = ShoquizViewModel.docs.appendingPathComponent(item.originalName)

        if FileManager.default.fileExists(atPath: destination.path) {
            let base = destination.deletingPathExtension().lastPathComponent
            let ext = destination.pathExtension
            destination = ShoquizViewModel.docs.appendingPathComponent("\(base) restored.\(ext)")
        }

        do {
            try FileManager.default.moveItem(at: source, to: destination)
            metadata.removeAll { $0.fileName == item.fileName }
        } catch {
            print("Failed to restore file:", error)
        }
    }

    static func deletePermanently(_ item: DeletedFileInfo) {
        try? FileManager.default.removeItem(at: folderURL.appendingPathComponent(item.fileName))
        metadata.removeAll { $0.fileName == item.fileName }
    }

    static func purgeExpired() {
        let cutoff = Calendar.current.date(byAdding: .day, value: -retentionDays, to: Date()) ?? Date()
        let expired = metadata.filter { $0.deletedDate < cutoff }

        for item in expired {
            try? FileManager.default.removeItem(at: folderURL.appendingPathComponent(item.fileName))
        }
        metadata.removeAll { $0.deletedDate < cutoff }
    }

    static func daysRemaining(for item: DeletedFileInfo) -> Int {
        let expiry = Calendar.current.date(byAdding: .day, value: retentionDays, to: item.deletedDate) ?? Date()
        return max(0, Calendar.current.dateComponents([.day], from: Date(), to: expiry).day ?? 0)
    }
}

struct RecentlyDeletedView: View {
    @ObservedObject var vm: ShoquizViewModel
    @State private var items: [DeletedFileInfo] = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if #available(iOS 16.0, *) {
            NavigationStack {
                Group {
                    if items.isEmpty {
                        if #available(iOS 17.0, *) {
                            ContentUnavailableView("No Recently Deleted Files", systemImage: "trash")
                        } else {
                            Text("No Recently Deleted Files")
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        List {
                            ForEach(items) { item in
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(item.originalName)
                                            .font(.headline)
                                        Text("\(RecentlyDeletedStore.daysRemaining(for: item)) days left")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button("Restore") {
                                        RecentlyDeletedStore.restore(item)
                                        reload()
                                        vm.loadFiles()
                                    }
                                    .buttonStyle(.borderedProminent)
                                }
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        RecentlyDeletedStore.deletePermanently(item)
                                        reload()
                                    } label: {
                                        Label("Delete", systemImage: "trash.fill")
                                    }
                                }
                            }
                        }
                    }
                }
                .navigationTitle("Recently Deleted")
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Done") { dismiss() }
                    }
                }
                .onAppear { reload() }
            }
        } else {
            NavigationView {
                
                Group {
                    if items.isEmpty {
                        if #available(iOS 17.0, *) {
                            ContentUnavailableView("No Recently Deleted Files", systemImage: "trash")
                        } else {
                            Text("No Recently Deleted Files")
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        List {
                            ForEach(items) { item in
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(item.originalName)
                                            .font(.headline)
                                        Text("\(RecentlyDeletedStore.daysRemaining(for: item)) days left")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button("Restore") {
                                        RecentlyDeletedStore.restore(item)
                                        reload()
                                        vm.loadFiles()
                                    }
                                    .buttonStyle(.borderedProminent)
                                }
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        RecentlyDeletedStore.deletePermanently(item)
                                        reload()
                                    } label: {
                                        Label("Delete", systemImage: "trash.fill")
                                    }
                                }
                            }
                        }
                    }
                }
                .navigationTitle("Recently Deleted")
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Done") { dismiss() }
                    }
                }
                .onAppear { reload() }
            }
        }

    }

    private func reload() {
        items = RecentlyDeletedStore.items()
    }
}

// MARK: - Archive

enum ArchiveStore {

    static let folderName = "Archive"

    static var folderURL: URL {
        let url = ShoquizViewModel.docs.appendingPathComponent(folderName, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

// MARK: - Move To Folder

struct MoveToFolderView: View {
    let file: URL
    @ObservedObject var vm: ShoquizViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var browseFolder: URL = ShoquizViewModel.docs
    @State private var subfolders: [URL] = []
    @State private var breadcrumbs: [URL] = []

    var body: some View {
        if #available(iOS 16.0, *) {
            NavigationStack {
                List {
                    Section {
                        Button {
                            vm.moveFile(file, toFolder: browseFolder)
                            dismiss()
                        } label: {
                            Label("Move Here", systemImage: "tray.and.arrow.down.fill")
                        }
                    }
                    
                    if !subfolders.isEmpty {
                        Section("Folders") {
                            ForEach(subfolders, id: \.self) { folder in
                                Button {
                                    breadcrumbs.append(browseFolder)
                                    browseFolder = folder
                                    reload()
                                } label: {
                                    Label(folder.lastPathComponent, systemImage: "folder.fill")
                                }
                            }
                        }
                    }
                }
                .navigationTitle(
                    browseFolder == ShoquizViewModel.docs
                    ? "Library"
                    : browseFolder.lastPathComponent
                )
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        if !breadcrumbs.isEmpty {
                            Button("Back") {
                                browseFolder = breadcrumbs.removeLast()
                                reload()
                            }
                        }
                    }
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Cancel") { dismiss() }
                    }
                }
                .onAppear { reload() }
            }
        } else {
            NavigationView {
                List {
                    Section {
                        Button {
                            vm.moveFile(file, toFolder: browseFolder)
                            dismiss()
                        } label: {
                            Label("Move Here", systemImage: "tray.and.arrow.down.fill")
                        }
                    }
                    
                    if !subfolders.isEmpty {
                        Section("Folders") {
                            ForEach(subfolders, id: \.self) { folder in
                                Button {
                                    breadcrumbs.append(browseFolder)
                                    browseFolder = folder
                                    reload()
                                } label: {
                                    Label(folder.lastPathComponent, systemImage: "folder.fill")
                                }
                            }
                        }
                    }
                }
                .navigationTitle(
                    browseFolder == ShoquizViewModel.docs
                    ? "Library"
                    : browseFolder.lastPathComponent
                )
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        if !breadcrumbs.isEmpty {
                            Button("Back") {
                                browseFolder = breadcrumbs.removeLast()
                                reload()
                            }
                        }
                    }
                    
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Cancel") {
                            dismiss()
                        }
                    }
                }
                .onAppear {
                    reload()
                }
            }
            .navigationViewStyle(.stack)
        }
    }
    

    private func reload() {
        let items = (try? FileManager.default.contentsOfDirectory(
            at: browseFolder,
            includingPropertiesForKeys: [.isDirectoryKey]
        )) ?? []

        subfolders = items.filter { url in
            guard let isDir = try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory,
                  isDir else { return false }

            let lower = url.lastPathComponent.lowercased()
            return !lower.hasSuffix(".shoquizbundle")
                && lower != "recentlydeleted"
                && !url.lastPathComponent.hasPrefix(".")
        }
        .sorted {
            $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending
        }
    }
}



// MARK: - Project Board
//
// Opens full-screen (like a quiz or study session does), and lays
// items out as a grid of tiles rather than a list — meant to feel
// like a board you're looking at, not a popup you're dismissing.

struct ProjectBoardView: View {
    let folder: URL
    @ObservedObject var vm: ShoquizViewModel
    let openInQuiz: (URL) -> Void
    let openInStudy: (URL) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var items: [URL] = []
    @State private var links: [ProjectItemLink] = []
    @State private var showFileImporter = false
    @State private var showAddLink = false
    @State private var showAddQuiz = false
    @State private var previewURL: IdentifiableURL?
    @State private var shareURL: IdentifiableURL?

    private static let quizExtensions: Set<String> = [
        "shoquizstudent", "shoquizstudentn", "shoquiz", "shobun", "shoquizn", "apkg"
    ]
    private static let imageExtensions: Set<String> = [
        "jpg", "jpeg", "png", "heic", "heif", "gif", "bmp", "tiff"
    ]

    private let boardColumns = [
        GridItem(.adaptive(minimum: 130, maximum: 170), spacing: 16)
    ]

    var body: some View {
        Group {
            if #available(iOS 16.0, *) {
                NavigationStack { boardBody }
            } else {
                NavigationView { boardBody }
                    .navigationViewStyle(.stack)
            }
        }
        .interactiveDismissDisabled(false)
    }

    private var boardBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if items.isEmpty && links.isEmpty {
                    emptyState
                }

                if !links.isEmpty {
                    boardSection(title: "Links") {
                        LazyVGrid(columns: boardColumns, spacing: 16) {
                            ForEach(links) { link in
                                linkTile(link)
                            }
                        }
                    }
                }

                if !items.isEmpty {
                    boardSection(title: "Files") {
                        LazyVGrid(columns: boardColumns, spacing: 16) {
                            ForEach(items, id: \.self) { item in
                                itemTile(item)
                            }
                        }
                    }
                }
            }
            .padding()
        }
        .navigationTitle(ProjectStore.meta(for: folder).name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button("Done") { dismiss() }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button {
                        showAddQuiz = true
                    } label: {
                        Label("Add Quiz from Library", systemImage: "graduationcap")
                    }
                    Button {
                        showFileImporter = true
                    } label: {
                        Label("Add File or Image", systemImage: "doc.badge.plus")
                    }
                    Button {
                        showAddLink = true
                    } label: {
                        Label("Add Link", systemImage: "link.badge.plus")
                    }
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .onAppear { reload() }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                ProjectStore.addFile(url, to: folder)
                reload()
            }
        }
        .sheet(isPresented: $showAddLink) {
            AddProjectLinkView { title, urlString in
                ProjectStore.addLink(title, urlString: urlString, to: folder)
                reload()
            }
        }
        .sheet(isPresented: $showAddQuiz) {
            AddQuizToProjectView(availableFiles: vm.allLibraryFiles()) { file in
                ProjectStore.addFile(file, to: folder)
                reload()
            }
        }
        .sheet(item: $previewURL) { wrapped in
            QuickLookPreview(url: wrapped.url)
        }
        .sheet(item: $shareURL) { wrapped in
            ShareSheet(items: [wrapped.url])
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "square.stack.3d.up")
                .font(.system(size: 50))
                .foregroundStyle(.secondary)

            Text("This board is empty")
                .font(.headline)

            Text("Add a quiz, a file or image, or a link using the + button above.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
    }

    @ViewBuilder
    private func boardSection<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.secondary)

            content()
        }
    }

    private func reload() {
        items = ProjectStore.items(in: folder)
        links = ProjectStore.meta(for: folder).links
    }

    @ViewBuilder
    private func linkTile(_ link: ProjectItemLink) -> some View {
        Button {
            if let url = URL(string: link.urlString) {
                UIApplication.shared.open(url)
            }
        } label: {
            VStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.blue.opacity(0.18))
                    .frame(height: 70)
                    .overlay {
                        Image(systemName: "link")
                            .font(.title2)
                            .foregroundStyle(.blue)
                    }

                Text(link.title)
                    .font(.subheadline)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.primary)
            }
            .padding(12)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                shareURL = IdentifiableURL(url: URL(string: link.urlString) ?? folder)
            } label: {
                Label("Share Link", systemImage: "square.and.arrow.up")
            }
            Button(role: .destructive) {
                ProjectStore.removeLink(link, from: folder)
                reload()
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private func itemTile(_ item: URL) -> some View {
        let ext = item.pathExtension.lowercased()

        Button {
            if Self.quizExtensions.contains(ext) {
                vm.selectedFile = item
                vm.loadFileAtURL(item)
                dismiss()
                DispatchQueue.main.async {
                    openInQuiz(item)
                }
            } else {
                previewURL = IdentifiableURL(url: item)
            }
        } label: {
            VStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 16)
                    .fill(tileColor(for: ext))
                    .frame(height: 70)
                    .overlay {
                        Image(systemName: iconName(for: ext))
                            .font(.title2)
                            .foregroundStyle(.white)
                    }

                Text(item.deletingPathExtension().lastPathComponent)
                    .font(.subheadline)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.primary)
            }
            .padding(12)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .contextMenu {
            if Self.quizExtensions.contains(ext) {
                Button {
                    vm.selectedFile = item
                    vm.loadFileAtURL(item)
                    dismiss()
                    DispatchQueue.main.async {
                        openInStudy(item)
                    }
                } label: {
                    Label("Open in Study", systemImage: "book")
                }
            }
            Button {
                shareURL = IdentifiableURL(url: item)
            } label: {
                Label("Share", systemImage: "square.and.arrow.up")
            }
            Button(role: .destructive) {
                ProjectStore.removeFile(item)
                reload()
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    private func tileColor(for ext: String) -> Color {
        if Self.quizExtensions.contains(ext) {
            return .indigo
        } else if Self.imageExtensions.contains(ext) {
            return .teal
        } else if ext == "pdf" {
            return .red
        } else {
            return .gray
        }
    }

    private func iconName(for ext: String) -> String {
        if Self.quizExtensions.contains(ext) {
            return "graduationcap.fill"
        } else if Self.imageExtensions.contains(ext) {
            return "photo.fill"
        } else if ext == "pdf" {
            return "doc.richtext.fill"
        } else {
            return "doc.fill"
        }
    }
}

// MARK: - Add Link to Project

struct AddProjectLinkView: View {
    let onAdd: (String, String) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var title: String = ""
    @State private var urlString: String = ""

    var body: some View {
        NavigationView {
            Form {
                TextField("Title", text: $title)
                TextField("https://...", text: $urlString)
                    .keyboardType(.URL)
                    .autocapitalization(.none)
            }
            .navigationTitle("Add Link")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Add") {
                        let finalURL = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
                        let finalTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        onAdd(finalTitle.isEmpty ? finalURL : finalTitle, finalURL)
                        dismiss()
                    }
                    .disabled(urlString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}

// MARK: - Add Quiz to Project

struct AddQuizToProjectView: View {
    let availableFiles: [URL]
    let onAdd: (URL) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            Group {
                if availableFiles.isEmpty {
                    Text("You don't have any quizzes in your library yet.")
                        .foregroundStyle(.secondary)
                        .padding()
                } else {
                    List(availableFiles, id: \.self) { file in
                        Button {
                            onAdd(file)
                            dismiss()
                        } label: {
                            Text(file.deletingPathExtension().lastPathComponent)
                        }
                    }
                }
            }
            .navigationTitle("Add Quiz")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}

// MARK: - QuickLook Preview (images, PDFs, documents inside a Project)

struct QuickLookPreview: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: QLPreviewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(url: url)
    }

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let url: URL
        init(url: URL) { self.url = url }

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }

        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }
}

// MARK: - Onboarding Mode Picker Page

struct OnboardingModePickerPage: View {
    @Binding var selection: LibraryMode

    var body: some View {
        VStack(spacing: 20) {
            Spacer()

            Image(systemName: "switch.2")
                .font(.system(size: 64))
                .foregroundStyle(Color.accentColor)

            Text("Pick Your Style")
                .font(.title.bold())
                .multilineTextAlignment(.center)

            Text("You can always change this later in Settings.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            VStack(spacing: 12) {
                ForEach(LibraryMode.allCases) { mode in
                    Button {
                        selection = mode
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: mode.icon)
                                .font(.title2)
                                .frame(width: 32)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(mode.displayName)
                                    .font(.headline)
                                Text(mode.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.leading)
                            }

                            Spacer()

                            if selection == mode {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(
                                    selection == mode
                                    ? Color.accentColor.opacity(0.12)
                                    : Color.secondary.opacity(0.08)
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 24)

            Spacer()
            Spacer()
        }
    }
}

// MARK: - Subject Quiz Picker

@available(iOS 16.0, *)
struct SubjectQuizPickerView: View {
    let allowsFreeText: Bool
    let onSubmit: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var freeTextSubject: String = ""
    @State private var pickedSubject: String = SubjectQuizPickerView.presetSubjects.first ?? ""

    static let presetSubjects = [
        "Math",
        "Biology",
        "Chemistry",
        "Physics",
        "History",
        "Geography",
        "English",
        "Foreign Language",
        "Computer Science",
        "Economics",
        "Government",
        "Psychology"
    ]

    var body: some View {
        NavigationStack {
            Form {
                if allowsFreeText {
                    Section("Subject") {
                        TextField(
                            "e.g. World War II, Cell Biology, Algebra",
                            text: $freeTextSubject
                        )
                    }
                } else {
                    Section("Subject") {
                        Picker("Subject", selection: $pickedSubject) {
                            ForEach(Self.presetSubjects, id: \.self) { subject in
                                Text(subject).tag(subject)
                            }
                        }
                        .classicInlinePickerStyle()
                    }

                    Section {
                        Text("Shoquiz+ members can type in any subject they want instead of choosing from this list.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Subject Quiz")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Start") {
                        let subject = allowsFreeText ? freeTextSubject : pickedSubject
                        onSubmit(subject)
                    }
                    .disabled(
                        allowsFreeText &&
                        freeTextSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    )
                }
            }
        }
    }
}

// MARK: - Multi-finger long press gesture bridge

final class GestureHostView: UIView {
    var onWindowAvailable: ((UIWindow) -> Void)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if let window {
            onWindowAvailable?(window)
        }
    }
}

struct MultiFingerLongPressView: UIViewRepresentable {
    let touchesRequired: Int
    let action: () -> Void

    func makeUIView(context: Context) -> GestureHostView {
        let view = GestureHostView(frame: .zero)
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        view.onWindowAvailable = { window in
            context.coordinator.attach(to: window)
        }
        return view
    }

    func updateUIView(_ uiView: GestureHostView, context: Context) {}

    func dismantleUIView(_ uiView: GestureHostView, coordinator: Coordinator) {
        coordinator.detach()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(touchesRequired: touchesRequired, action: action)
    }

    final class Coordinator: NSObject {
        private let touchesRequired: Int
        private let action: () -> Void
        private weak var window: UIWindow?
        private var recognizer: UILongPressGestureRecognizer?

        init(touchesRequired: Int, action: @escaping () -> Void) {
            self.touchesRequired = touchesRequired
            self.action = action
        }

        func attach(to window: UIWindow) {
            guard self.window !== window else { return }
            detach()

            self.window = window

            let recognizer = UILongPressGestureRecognizer(
                target: self,
                action: #selector(handleLongPress(_:))
            )
            recognizer.numberOfTouchesRequired = touchesRequired
            recognizer.minimumPressDuration = 1.0
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesBegan = false

            window.addGestureRecognizer(recognizer)
            self.recognizer = recognizer
        }

        func detach() {
            if let recognizer, let window {
                window.removeGestureRecognizer(recognizer)
            }
            recognizer = nil
        }

        @objc private func handleLongPress(_ recognizer: UILongPressGestureRecognizer) {
            guard recognizer.state == .began else { return }
            action()
        }
    }
}

extension View {
    func onThreeFingerLongPress(perform action: @escaping () -> Void) -> some View {
        self.background(MultiFingerLongPressView(touchesRequired: 3, action: action))
    }

    func onFourFingerLongPress(perform action: @escaping () -> Void) -> some View {
        self.background(MultiFingerLongPressView(touchesRequired: 4, action: action))
    }
    func onFiveFingerLongPress(perform action: @escaping () -> Void) -> some View {
        self.background(MultiFingerLongPressView(touchesRequired: 5, action: action))
    }
}

// MARK: - HTML Code Preview

struct HTMLCodePreview: UIViewRepresentable {
    let html: String

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.isOpaque = false
        webView.backgroundColor = .clear
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        uiView.loadHTMLString(html, baseURL: nil)
    }
}



// MARK: - Explain Question AI
private struct ExplainQuestionEvaluation: Decodable {
    let isCorrect: Bool
}

enum ExplainQuestionAI {

    static let gradingInstructions = """
    You are grading an educational explanation question.

    Decide whether the student's answer demonstrates that they
    understand and correctly answer the question.

    The student's answer does NOT need to use the same wording as
    the reference answer.

    Accept:
    - Correct facts expressed in different words.
    - Concise answers that contain the important information.
    - Answers that contain only part of the reference answer if that
      part directly and correctly answers the question.
    - Minor spelling, grammar, or wording mistakes that do not change
      the meaning.
    - Not having every single piece of information from the original
      if the explanation doesn't explicitly specify it has to.

    Reject:
    - Factually incorrect answers.
    - Answers that contradict the reference answer.
    - Answers that are unrelated to the question.
    - Answers that are too vague to demonstrate understanding.

    Do not require the student to reproduce the reference answer.
    Judge semantic correctness and whether the answer actually
    satisfies the question.

    Return only the structured evaluation.
    """

    static func evaluate(
        question: String,
        referenceAnswer: String,
        studentAnswer: String
    ) async -> Bool? {

        let prompt = """
        Question:
        \(question)

        Reference answer:
        \(referenceAnswer)

        Student's answer:
        \(studentAnswer)

        Determine whether the student's answer should receive credit.
        """

        do {
            let response = try await ShoquizAI.completeJSON(
                ExplainQuestionEvaluation.self,
                system: Self.gradingInstructions,
                prompt: prompt
            )
            return response.isCorrect

        } catch {
            print("Explain question AI evaluation failed:", error)
            return nil
        }
    }
}

// MARK: - HTML Question AI



private struct HTMLQuestionEvaluation: Decodable {
    let isCorrect: Bool
}

enum HTMLQuestionAI {

    static let gradingInstructions = """
    You are grading an HTML/CSS/JS coding question.

    Decide whether the student's code correctly implements what
    the question asked for. Use the reference code only as one
    example solution - the student's code can use different tags,
    attribute order, variable names, or structure as long as it
    is functionally equivalent.

    Accept:
    - Functionally equivalent code, even if written differently.
    - Minor differences in formatting, whitespace, or quote style.

    Reject:
    - Code that doesn't fulfill the request.
    - Invalid or unparsable HTML.
    - Code unrelated to the question.

    Return only the structured evaluation.
    """

    static func evaluate(
        question: String,
        referenceCode: String,
        studentCode: String
    ) async -> Bool? {

        let prompt = """
        Question:
        \(question)

        Reference code:
        \(referenceCode)

        Student's code:
        \(studentCode)

        Determine whether the student's code should receive credit.
        """

        do {
            let response = try await ShoquizAI.completeJSON(
                HTMLQuestionEvaluation.self,
                system: Self.gradingInstructions,
                prompt: prompt
            )
            return response.isCorrect

        } catch {
            print("HTML question AI evaluation failed:", error)
            return nil
        }
    }
}

// MARK: - Subject Quiz AI
private struct SubjectQuizSelection: Decodable {
    let selectedKeys: [String]
}

enum SubjectQuizAI {

    static func selectQuestions(
        subject: String,
        candidates: [(key: String, prompt: String)]
    ) async -> [String]? {
        let instructions = """
            You are helping a student build a quick study quiz.

            You will be given a subject the student wants to study and a
            list of question keys with their prompt text, pulled from the
            student's own quiz decks.

            Pick the questions that are most relevant to the requested
            subject. Aim for 10 to 30 questions total, but only include
            questions that are genuinely related to the subject - if fewer
            than 10 relevant questions exist, return only those, even if
            that means returning fewer than 10.

            Only return keys exactly as they were given to you. Never
            invent, rename, or reformat a key.
            """

        let limited = candidates.prefix(400)

        let listing = limited
            .map { "\($0.key): \($0.prompt)" }
            .joined(separator: "\n")

        let prompt = """
        Subject: \(subject)

        Candidate questions:
        \(listing)

        Return only the selected keys, most relevant first.
        """

        do {
            let response = try await ShoquizAI.completeJSON(
                SubjectQuizSelection.self,
                system: instructions,
                prompt: prompt
            )
            let allowedKeys = Set(limited.map(\.key))
            return response.selectedKeys.filter { allowedKeys.contains($0) }

        } catch {
            print("Subject quiz AI selection failed:", error)
            return nil
        }
    }
}

// MARK: - Zip support (ZIPFoundation only on supported OS versions)

enum ZipSupport {
    static func unzip(_ source: URL, to destination: URL) throws {
        #if canImport(ZIPFoundation)
        if #available(iOS 15.0, *) {
            try FileManager.default.unzipItem(at: source, to: destination)
            return
        }
        #endif
        throw NSError(
            domain: "ShoquizZip",
            code: 100,
            userInfo: [
                NSLocalizedDescriptionKey:
                    "Importing .apkg and .shobun files isn't supported on this iOS version."
            ]
        )
    }
}

// MARK: - ViewModel

@MainActor
final class ShoquizViewModel: ObservableObject {
    
    @Published var files: [URL] = []
    @Published var selectedFile: URL? {
        didSet { fullQuestions = []; skippedGroups = [] }
    }
    @Published var data: ShoquizData?
    @Published var bundleFolder: URL?
    @Published var wlpMode: Bool = false

    // MARK: Folders

    @Published var currentFolder: URL = ShoquizViewModel.docs
    @Published var folders: [URL] = []
    @Published var folderStack: [URL] = []
    
    @Published var questions: [(String, Question)] = []
    @Published var results: [QuizResult] = []
    @Published var selectedChoice: String = ""
    @Published var userPlacements: [String: String] = [:]
    
    @Published var currentIndex: Int = 0
    @Published var userAnswer: String = ""
    
    @Published var quizActive: Bool = false
    @Published var quizFinished: Bool = false
    @Published var quizStarted: Bool = false
    
    @Published var quizPoints: Int =
    UserDefaults.standard.integer(forKey: "quizPoints")

    // MARK: Exam Lock

    @Published var cramMode: Bool = false
    @Published var cramWrongCounts: [String: Int] = [:]

    // MARK: Quiz Start Settings

    enum TimerOption: String, CaseIterable {
        case tenMinutes = "10 min"
        case twentyMinutes = "20 min"
        case custom = "Custom"
    }


    
    @Published var shuffleQuestions: Bool = true
    @Published var reuseAnswers: Bool = false
    private var reuseSeed: UInt64 = .random(in: .min ... .max)
    @Published var timerEnabled: Bool = false
    @Published var timerOption: TimerOption = .tenMinutes
    @Published var customTimerMinutes: Int = 15

    @Published var timerActive: Bool = false
    @Published var timeRemaining: Int = 0
    private var timerCancellable: AnyCancellable?
    
    private var quizStartedAt = Date()
    private var countsForClassKit = true
    private var questionShownAt = Date()
    private func lap() -> Double {
        let s = Date().timeIntervalSince(questionShownAt)
        questionShownAt = Date()
        return (s * 10).rounded() / 10
    }

    func syncWidgetData(cardColorsCount: Int) {
        let quizzes: [SharedQuizInfo] = files.map { file in
            let colorKey = "quizColor-\(file.lastPathComponent)"
            let secondarycolorKey = "quizColor2-\(file.lastPathComponent)"
            let symbolKey = "quizSymbol-\(file.lastPathComponent)"
            
            let colorIndex = UserDefaults.standard.object(forKey: colorKey) as? Int ?? 0
            let secondarycolorindex = UserDefaults.standard.object(forKey: secondarycolorKey) as? Int ?? 0
            let symbolIndex = UserDefaults.standard.object(forKey: symbolKey) as? Int ?? 0
            
            return SharedQuizInfo(
                fileName: file.lastPathComponent,
                displayName: file.deletingPathExtension().lastPathComponent,
                colorIndex: colorIndex,
                secondaryColorIndex: secondarycolorindex,
                symbolIndex: symbolIndex
            )
        }
        
        let shared = SharedWidgetData(quizzes: quizzes, quizPoints: quizPoints)
        WidgetSharedStore.save(shared)
        WidgetCenter.shared.reloadAllTimelines()
    }
    
    static var docs: URL {
    #if targetEnvironment(macCatalyst)
        return MacSaveFolder.url
    #else
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    #endif
    }
    
// MARK: Shoquiz Siri Quiz Sync

    enum ShoquizSiriQuizSync {

        static let appGroup =
            "group.ido.Shoquiz-NiOS"

        static let folder =
            "SiriQuizzes"

        static func sync() {

            guard let container =
                FileManager.default.containerURL(
                    forSecurityApplicationGroupIdentifier:
                        appGroup
                )
            else {
                return
            }

            let destination =
                container.appendingPathComponent(
                    folder,
                    isDirectory: true
                )

            try? FileManager.default.createDirectory(
                at: destination,
                withIntermediateDirectories: true
            )

            let documents =
                FileManager.default.urls(
                    for: .documentDirectory,
                    in: .userDomainMask
                )[0]

            guard let files =
                try? FileManager.default.contentsOfDirectory(
                    at: documents,
                    includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]
                )
            else {
                return
            }

            if let existing =
                try? FileManager.default.contentsOfDirectory(
                    at: destination,
                    includingPropertiesForKeys: nil
                )
            {
                for file in existing {
                    try? FileManager.default.removeItem(
                        at: file
                    )
                }
            }

            for file in files {

                let ext =
                    file.pathExtension.lowercased()

                guard ext == "shoquiz" ||
                      ext == "shoquizn"
                else {
                    continue
                }

                let target =
                    destination.appendingPathComponent(
                        file.lastPathComponent
                    )

                try? FileManager.default.copyItem(
                    at: file,
                    to: target
                )
            }
        }
    }
    
    init() {
        loadFiles()

        if #available(iOS 27.0, *) {
            ShoquizSiriQuizSync.sync()
        }
    }
    
    func loadFiles() {
        do {
            let items = try FileManager.default.contentsOfDirectory(
                at: currentFolder,
                includingPropertiesForKeys: [
                    .isDirectoryKey,
                    .nameKey,
                    .pathKey
                ]
            )

            var quizFiles: [URL] = []
            var subFolders: [URL] = []

            for url in items {
                print(
                    "Shoquiz directory item:",
                    url.lastPathComponent,
                    "| extension:",
                    url.pathExtension,
                    "| path:",
                    url.path
                )

                let values = try url.resourceValues(
                    forKeys: [.isDirectoryKey]
                )

                let isDirectory = values.isDirectory ?? false

                if isDirectory {
                    let lower = url.lastPathComponent.lowercased()

                    if lower.hasSuffix(".shoquizbundle") {
                        quizFiles.append(url)
                        continue
                    }

                    if lower == "recentlydeleted" || lower == "archive" || lower == "projects" {
                        continue
                    }

                    if url.lastPathComponent.hasPrefix(".") {
                        continue
                    }

                    subFolders.append(url)
                    continue
                }

                let ext = url.pathExtension
                    .trimmingCharacters(
                        in: .whitespacesAndNewlines
                    )
                    .lowercased()

                if ext == "shoquizstudent" ||
                    ext == "shoquizstudentn" ||
                    ext == "shoquiz" ||
                    ext == "shobun" ||
                    ext == "shoquizn" ||
                    ext == "apkg" {
                    quizFiles.append(url)
                }
            }

            files = quizFiles
            folders = subFolders.sorted {
                $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending
            }

            print("Detected Shoquiz files:")

            for file in files {
                print(
                    "  -",
                    file.lastPathComponent,
                    "|",
                    file.pathExtension
                )
            }
            syncWidgetData(cardColorsCount: 12)
            #if !targetEnvironment(macCatalyst)
            PhoneWatchSync.shared.pushAllFromLibrary()
            #endif
        } catch {
            print("Failed to load files:", error)
            files = []
            folders = []
        }
        
        ClassKitManager.shared.publish(files: files)
    }

    // MARK: Folder Management

    func navigateToFolder(_ folder: URL) {
        folderStack.append(currentFolder)
        currentFolder = folder
        loadFiles()
    }

    func navigateUp() {
        guard let previous = folderStack.popLast() else { return }
        currentFolder = previous
        loadFiles()
    }

    func navigateToRoot() {
        folderStack.removeAll()
        currentFolder = Self.docs
        loadFiles()
    }

    func createFolder(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let newFolderURL = currentFolder.appendingPathComponent(trimmed, isDirectory: true)

        do {
            try FileManager.default.createDirectory(
                at: newFolderURL,
                withIntermediateDirectories: false
            )
            loadFiles()
        } catch {
            print("Failed to create folder:", error)
        }
    }

    func renameFolder(_ folder: URL, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let destination = folder
            .deletingLastPathComponent()
            .appendingPathComponent(trimmed, isDirectory: true)

        do {
            try FileManager.default.moveItem(at: folder, to: destination)
            loadFiles()
        } catch {
            print("Failed to rename folder:", error)
        }
    }

    func deleteFolder(_ folder: URL) {
        do {
            try FileManager.default.removeItem(at: folder)
            loadFiles()
        } catch {
            print("Failed to delete folder:", error)
        }
    }

    func moveFile(_ file: URL, toFolder folder: URL) {
        let destination = folder.appendingPathComponent(file.lastPathComponent)

        do {
            try FileManager.default.moveItem(at: file, to: destination)

            if selectedFile == file {
                selectedFile = destination
            }

            loadFiles()
        } catch {
            print("Failed to move file:", error)
        }
    }
    
    func addQuizPoints(_ points: Int) {
        quizPoints += points
        UserDefaults.standard.set(
            quizPoints,
            forKey: "quizPoints"
        )
    }
    func setQuizPoints(_ value: Int) {
        quizPoints = value
        UserDefaults.standard.set(
            quizPoints,
            forKey: "quizPoints"
        )
    }
    
    func isTrophyOverridden(_ title: String) -> Bool {
        UserDefaults.standard.bool(forKey: "trophyOverride-\(title)")
    }
    
    func setTrophyOverride(_ title: String, unlocked: Bool) {
        UserDefaults.standard.set(unlocked, forKey: "trophyOverride-\(title)")
        objectWillChange.send()
    }
    
    // MARK: FIXED: file picker load + copy into Documents
    func loadFileAtURL(_ url: URL) {
        do {
            
            let access = url.startAccessingSecurityScopedResource()
            
            defer {
                if access {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            
            let ext = url.pathExtension.lowercased()
            
            // APKG
            if ext == "apkg" {
                try loadAPKG(url)
                return
            }
            
            // SHOBUN
            if ext == "shobun" {
                try loadShobun(url)
                return
            }
            
            // SHOQUIZ BUNDLE
            if ext == "shoquizbundle" {
                try loadShoquizBundle(url)
                return
            }
            
            // shoquiz
            if ext == "shoquiz" || ext == "shoquizn" || ext == "shoquizstudent" || ext == "shoquizstudentn" {
                let raw = try Data(contentsOf: url)
                
                let decoded =
                try JSONDecoder().decode(
                    ShoquizData.self,
                    from: raw
                    )
            }
            
            // Normal JSON-based quiz files
            let raw = try Data(contentsOf: url)

            let decoded =
            try JSONDecoder().decode(
                ShoquizData.self,
                from: raw
            )

            data = decoded
            reuseAnswers = peekReuseFlag(raw)   // thank you claude
            bundleFolder = nil

            build()
            reset()
            loadFiles()
            
        } catch {
            print("Decode error:", error)
        }
    }
    
    func loadSelected() {
        guard let url = selectedFile else { return }
        loadFileAtURL(url)
    }
    
    func build() {
        guard let q = data?.questions else { return }
        questions = q.sorted { $0.key < $1.key }
        if let deck = selectedFile?.lastPathComponent {
            SRSStore.shared.noteKeys(deck: deck, keys: Array(q.keys))
        }
    }
    
    func reset() {
        if quizActive && !quizFinished {
            ClassKitManager.shared.runAbandoned()
            Analytics.shared.track("quiz_abandoned", [
                "answered": results.count, "total": questions.count,
                "seconds": Int(Date().timeIntervalSince(quizStartedAt))
            ])
        }
        stopTimer()
        wlpMode = false
        results = []
        currentIndex = 0
        userAnswer = ""
        userPlacements = [:]
        quizActive = false
        quizFinished = false
        quizStarted = false
        cramMode = false
        cramWrongCounts = [:]
    }
    
    func startQuiz() {
        if shuffleQuestions {
            questions.shuffle()
        }
        quizStarted = true
        quizActive = true
        quizStartedAt = Date(); questionShownAt = Date()
        countsForClassKit = true
        if let deck = selectedFile?.lastPathComponent {
            ClassKitManager.shared.runStarted(deck: deck)
        }
        Analytics.shared.track("quiz_start", [
            "questions": questions.count, "timer": timerEnabled, "shuffle": shuffleQuestions,
            "exam_lock": cramMode, "wlp": wlpMode, "retry": false
        ])
        startTimerIfNeeded()
    }

    private func startTimerIfNeeded() {
        timerCancellable?.cancel()
        timerActive = false

        guard timerEnabled else { return }

        let minutes: Int
        switch timerOption {
        case .tenMinutes: minutes = 10
        case .twentyMinutes: minutes = 20
        case .custom: minutes = max(1, customTimerMinutes)
        }
    

        timeRemaining = minutes * 60
        timerActive = true

        timerCancellable = Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self, self.timerActive else { return }
                if self.timeRemaining > 0 {
                    self.timeRemaining -= 1
                } else {
                    self.timerActive = false
                    self.timerCancellable?.cancel()
                    self.quizActive = false
                    self.quizFinished = true
                    Analytics.shared.track("quiz_timeout", ["answered": self.results.count, "total": self.questions.count])
                    ClassKitManager.shared.runAbandoned()
                }
            }
    }

    func stopTimer() {
        timerActive = false
        timerCancellable?.cancel()
    }
    
    // MARK: - Retry Missed Questions

    func startRetry(of missedKeys: [String]) {
        guard let allQuestions = data?.questions else { return }

        questions = missedKeys.compactMap { key in
            allQuestions[key].map { (key, $0) }
        }
        countsForClassKit = false
        results = []
        currentIndex = 0
        userAnswer = ""
        userPlacements = [:]
        selectedChoice = ""
        quizFinished = false
        quizActive = true
        quizStarted = true
        cramWrongCounts = [:]
        quizStartedAt = Date(); questionShownAt = Date()
        Analytics.shared.track("quiz_start", ["questions": questions.count, "retry": true, "wlp": wlpMode])
    }
    
    
    // MARK: - Anki APKG Support
    
    private struct AnkiNote {
        let id: Int64
        let fields: [String]
    }
    
    private func stripHTML(_ value: String) -> String {
        var text = value
        
        text = text.replacingOccurrences(
            of: "<br>",
            with: "\n",
            options: .caseInsensitive
        )
        
        text = text.replacingOccurrences(
            of: "<br/>",
            with: "\n",
            options: .caseInsensitive
        )
        
        text = text.replacingOccurrences(
            of: "<br />",
            with: "\n",
            options: .caseInsensitive
        )
        
        text = text.replacingOccurrences(
            of: "<[^>]+>",
            with: "",
            options: .regularExpression
        )
        
        text = text.replacingOccurrences(of: "&nbsp;", with: " ")
        text = text.replacingOccurrences(of: "&amp;", with: "&")
        text = text.replacingOccurrences(of: "&lt;", with: "<")
        text = text.replacingOccurrences(of: "&gt;", with: ">")
        text = text.replacingOccurrences(of: "&quot;", with: "\"")
        text = text.replacingOccurrences(of: "&#39;", with: "'")
        
        return text
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    private func apkgMediaFiles(in folder: URL) -> [String: String] {
        let mediaURL = folder.appendingPathComponent("media")
        
        guard
            let data = try? Data(contentsOf: mediaURL),
            let object = try? JSONSerialization.jsonObject(with: data),
            let dictionary = object as? [String: Any]
        else {
            return [:]
        }
        
        var result: [String: String] = [:]
        
        for (key, value) in dictionary {
            if let filename = value as? String {
                result[key] = filename
            }
        }
        
        return result
    }
    
    private func extractMediaNames(from html: String) -> [String] {
        var names: [String] = []
        
        let imagePattern =
        #"<img[^>]+src\s*=\s*["']([^"']+)["']"#
        
        if let regex = try? NSRegularExpression(
            pattern: imagePattern,
            options: [.caseInsensitive]
        ) {
            let range = NSRange(
                html.startIndex..<html.endIndex,
                in: html
            )
            
            for match in regex.matches(
                in: html,
                range: range
            ) {
                if let matchRange = Range(
                    match.range(at: 1),
                    in: html
                ) {
                    names.append(String(html[matchRange]))
                }
            }
        }
        
        return names
    }
    
    private func readSQLiteString(
        _ statement: OpaquePointer?,
        _ column: Int32
    ) -> String {
        guard let value = sqlite3_column_text(statement, column) else {
            return ""
        }
        
        return String(
            cString: value
        )
    }
    
    private func loadAnkiNotes(
        databaseURL: URL
    ) throws -> [AnkiNote] {
        
        var database: OpaquePointer?
        
        guard sqlite3_open(
            databaseURL.path,
            &database
        ) == SQLITE_OK else {
            throw NSError(
                domain: "ShoquizAPKG",
                code: 1,
                userInfo: [
                    NSLocalizedDescriptionKey:
                        "Could not open Anki database."
                ]
            )
        }
        
        defer {
            sqlite3_close(database)
        }
        
        let query = """
            SELECT id, flds
            FROM notes
            ORDER BY id
            """
        
        var statement: OpaquePointer?
        
        guard sqlite3_prepare_v2(
            database,
            query,
            -1,
            &statement,
            nil
        ) == SQLITE_OK else {
            throw NSError(
                domain: "ShoquizAPKG",
                code: 2,
                userInfo: [
                    NSLocalizedDescriptionKey:
                        "Could not read Anki notes."
                ]
            )
        }
        
        defer {
            sqlite3_finalize(statement)
        }
        
        var notes: [AnkiNote] = []
        
        while sqlite3_step(statement) == SQLITE_ROW {
            
            let id =
            sqlite3_column_int64(
                statement,
                0
            )
            
            let fields =
            readSQLiteString(
                statement,
                1
            )
            
            let splitFields =
            fields.components(
                separatedBy: "\u{1F}"
            )
            
            notes.append(
                AnkiNote(
                    id: id,
                    fields: splitFields
                )
            )
        }
        
        return notes
    }
    
    func loadAPKG(_ url: URL) throws {
        
        let temp =
        FileManager.default.temporaryDirectory
            .appendingPathComponent(
                "ShoquizAPKG-\(UUID().uuidString)"
            )
        
        try FileManager.default.createDirectory(
            at: temp,
            withIntermediateDirectories: true
        )
        
        try ZipSupport.unzip(url, to: temp)
        
        let databaseURL: URL
        
        let anki21 =
        temp.appendingPathComponent(
            "collection.anki21"
        )
        
        let anki2 =
        temp.appendingPathComponent(
            "collection.anki2"
        )
        
        if FileManager.default.fileExists(
            atPath: anki21.path
        ) {
            databaseURL = anki21
        } else if FileManager.default.fileExists(
            atPath: anki2.path
        ) {
            databaseURL = anki2
        } else {
            throw NSError(
                domain: "ShoquizAPKG",
                code: 3,
                userInfo: [
                    NSLocalizedDescriptionKey:
                        "This APKG does not contain an Anki collection."
                ]
            )
        }
        
        let notes =
        try loadAnkiNotes(
            databaseURL: databaseURL
        )
        
        guard !notes.isEmpty else {
            throw NSError(
                domain: "ShoquizAPKG",
                code: 4,
                userInfo: [
                    NSLocalizedDescriptionKey:
                        "This Anki package contains no notes."
                ]
            )
        }
        
        let media =
        apkgMediaFiles(
            in: temp
        )
        
        var questions:
        [String: Question] = [:]
        
        for (index, note) in notes.enumerated() {
            
            guard !note.fields.isEmpty else {
                continue
            }
            
            let front =
            stripHTML(
                note.fields[0]
            )
            
            guard !front.isEmpty else {
                continue
            }
            
            let back =
            note.fields.count > 1
            ? stripHTML(note.fields[1])
            : ""
            
            let rawFront =
            note.fields[0]
            
            let imageNames =
            extractMediaNames(
                from: rawFront
            )
            
            var bun:
            [String]? = nil
            
            if let firstImage = imageNames.first {
                
                if let realFilename =
                    media.first(where: {
                        $0.value == firstImage
                    })?.value {
                    
                    bun = [realFilename]
                } else if media[firstImage] != nil {
                    
                    bun = [media[firstImage]!]
                } else {
                    
                    bun = [firstImage]
                }
            }
            
            let key =
            "Anki \(index + 1)"
            
            questions[key] =
            Question(
                type: ["typed"],
                prompts: [front],
                bun: bun,
                answers: [back],
                checkanswers: nil,
                wronganswers: nil
                
            )
        }
        
        guard !questions.isEmpty else {
            throw NSError(
                domain: "ShoquizAPKG",
                code: 5,
                userInfo: [
                    NSLocalizedDescriptionKey:
                        "No usable Anki cards were found."
                ]
            )
        }
        
        data =
        ShoquizData(
            questions: questions
        )
        
        bundleFolder = temp
        
        build()
        reset()
        loadFiles()
    }
    
    
    // shobun
    func loadShobun(_ url: URL) throws {
        
        let temp =
        FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        
        try FileManager.default.createDirectory(
            at: temp,
            withIntermediateDirectories: true
        )
        
        try ZipSupport.unzip(url, to: temp)
        
        let items =
        try FileManager.default.contentsOfDirectory(
            at: temp,
            includingPropertiesForKeys: nil
        )
        
        guard let bundle =
                items.first(
                    where: {
                        $0.pathExtension == "shoquizbundle"
                    }
                )
        else {
            throw NSError()
        }
        
        try loadShoquizBundle(bundle)
    }
    
    struct BundleInfo: Codable {
        var title: String
        var file: String
    }
    
    func loadShoquizBundle(
        _ bundleURL: URL
    ) throws {
        
        let infoURL =
        bundleURL.appendingPathComponent("info")
        
        let infoData =
        try Data(contentsOf: infoURL)
        
        let info =
        try JSONDecoder()
            .decode(
                BundleInfo.self,
                from: infoData
            )
        
        let quizURL =
        bundleURL.appendingPathComponent(
            info.file
        )
        
        let quizData =
        try Data(contentsOf: quizURL)
        
        let decoded =
        try JSONDecoder()
            .decode(
                ShoquizData.self,
                from: quizData
            )
        
        data = decoded
        bundleFolder = bundleURL
        
        build()
        reset()
        loadFiles()
    }
    
    func imageForCurrentQuestion() -> UIImage? {
        
        guard
            currentIndex < questions.count,
            let folder = bundleFolder
        else {
            return nil
        }
        
        let (_, question) =
        questions[currentIndex]
        
        guard
            let name =
                question.bun?.first,
            name != "none"
        else {
            return nil
        }
        
        let url =
        folder.appendingPathComponent(
            name
        )
        
        return UIImage(contentsOfFile: url.path)
    }
    
    // Trophies
    
    static let allTrophyDefinitions: [(title: String, subtitle: String, color: Color, threshold: Int)] = [
        ("Start the grind!", "Do your first quiz.", .green, 1),
        ("10 Day course", "Reach 1,000 quiz points.", .green, 1000),
        ("Memory of a goldfish.", "Reach 20,000 quiz points.", .purple, 20_000),
        ("Master of the class!", "Reach 100,000 quiz points.", .purple, 100_000),
        ("Too much!!", "Reach 100,000,000 quiz points.", .yellow, 100_000_000)
    ]
    
    var trophies: [Trophy] {
        
        Self.allTrophyDefinitions.compactMap { def in
            
            let naturallyUnlocked = quizPoints >= def.threshold
            let overrideKey = "trophyOverride-\(def.title)"
            
            let unlocked: Bool
            
            if UserDefaults.standard.object(forKey: overrideKey) != nil {
                unlocked = UserDefaults.standard.bool(forKey: overrideKey)
            } else {
                unlocked = naturallyUnlocked
            }
            
            guard unlocked else { return nil }
            
            return Trophy(
                title: def.title,
                subtitle: def.subtitle,
                color: def.color
            )
        }
    }
    
    func submit() {
        guard currentIndex < questions.count else { return }
        
        let (key, q) = questions[currentIndex]
        let deckName = selectedFile?.lastPathComponent ?? "unknown"

        if let format = customFormat(for: q),
           format.responseMode == .typed,
           format.matchingRule == .shoquizAI {
            guard ShoquizAI.isAvailable else {
                skipCurrentQuestion()
                return
            }

            let studentAnswer = userAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !studentAnswer.isEmpty else { return }
            if !quizActive { quizActive = true }

            Task { @MainActor in
                let evaluation = await ExplainQuestionAI.evaluate(
                    question: q.prompts.first ?? "",
                    referenceAnswer: (q.answers ?? []).joined(separator: " / "),
                    studentAnswer: studentAnswer
                )
                guard let isCorrect = evaluation else {
                    skipCurrentQuestion()
                    return
                }
                recordSubmittedAnswer(isCorrect,
                                      key: key,
                                      question: q,
                                      studentAnswer: studentAnswer,
                                      correctAnswers: q.answers ?? [])
            }
            return
        }

        if let format = customFormat(for: q), format.responseMode == .positioning {
            if !quizActive { quizActive = true }

            let placements = q.customPlacements ?? []
            let targetNames = Dictionary(uniqueKeysWithValues: (format.targetPositions).map { ($0.id, $0.name) })
            let expectedAnswers = placements.map { "\($0.item) → \(targetNames[$0.target] ?? $0.target)" }
            let isCorrect = !placements.isEmpty
                && userPlacements.count == placements.count
                && placements.allSatisfy { userPlacements[$0.item] == $0.target }
            let submitted = placements.map { placement in
                let selectedID = userPlacements[placement.item]
                return "\(placement.item) → \(selectedID.flatMap { targetNames[$0] } ?? "Unplaced")"
            }.joined(separator: ", ")
            recordSubmittedAnswer(isCorrect,
                                  key: key,
                                  question: q,
                                  studentAnswer: submitted,
                                  correctAnswers: expectedAnswers)
            return
        }
        
        // MARK: - Explain Question
        if q.type.contains("explain") {

            guard ShoquizAI.isAvailable else {
                skipCurrentQuestion()
                return
            }
            
            let question = q.prompts.first ?? ""
            let referenceAnswer = q.answers?.first ?? ""
            let studentAnswer = userAnswer.trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            
            guard !studentAnswer.isEmpty else {
                return
            }
            
            if !quizActive {
                quizActive = true
            }
            
            Task { @MainActor in
                
                let evaluation = await ExplainQuestionAI.evaluate(
                    question: question,
                    referenceAnswer: referenceAnswer,
                    studentAnswer: studentAnswer
                )
                
                guard let isCorrect = evaluation else {
                    skipCurrentQuestion()
                    return
                }
                Analytics.shared.track("question_answered", ["correct": isCorrect, "type": q.type.first ?? "unknown", "seconds": lap()])
          
                if cramMode && !isCorrect {
                    cramWrongCounts[key, default: 0] += 1
                    questions.append((key, q))
                } else {
                    results.append(
                        QuizResult(
                            question: key,
                            userAnswer: studentAnswer,
                            correctAnswers: q.answers ?? [],
                            isCorrect: isCorrect,
                            type: q.type
                        )
                    )
                }
                
                userAnswer = ""
                userPlacements = [:]
                selectedChoice = ""
                currentIndex += 1
                
                finishQuizIfNeeded()
            }
            
            return
        }

        // MARK: - HTML Code Question
        if q.type.contains("html") {

            guard ShoquizAI.isAvailable else {
                skipCurrentQuestion()
                return
            }

            let question = q.prompts.first ?? ""
            let referenceCode = q.refrence?.first ?? ""
            let studentCode = userAnswer.trimmingCharacters(
                in: .whitespacesAndNewlines
            )

            guard !studentCode.isEmpty else {
                return
            }

            if !quizActive {
                quizActive = true
            }

            Task { @MainActor in

                let evaluation = await HTMLQuestionAI.evaluate(
                    question: question,
                    referenceCode: referenceCode,
                    studentCode: studentCode
                )

                guard let isCorrect = evaluation else {
                    skipCurrentQuestion()
                    return
                }
                Analytics.shared.track("question_answered", ["correct": isCorrect, "type": q.type.first ?? "unknown", "seconds": lap()])
              

                if cramMode && !isCorrect {
                    cramWrongCounts[key, default: 0] += 1
                    questions.append((key, q))
                } else {
                    results.append(
                        QuizResult(
                            question: key,
                            userAnswer: studentCode,
                            correctAnswers: q.refrence ?? [],
                            isCorrect: isCorrect,
                            type: q.type
                        )
                    )
                }

                userAnswer = ""
                userPlacements = [:]
                selectedChoice = ""
                currentIndex += 1

                finishQuizIfNeeded()
            }

            return
        }
        
        // MARK: - Normal Questions
        
        if !quizActive {
            quizActive = true
        }
        
        let correct: [String]
        
        if q.type.contains("typed") {
            
            correct = q.answers ?? []
            
        } else if q.type.contains("blank") {

            correct = q.blank ?? []

        } else {
            
            correct =
            (q.checkanswers ?? [])
                .flatMap { item in
                    item
                        .split(separator: ",")
                        .map {
                            $0.trimmingCharacters(
                                in: .whitespacesAndNewlines
                            )
                        }
                }
        }
        
        let isCorrect: Bool
        if let format = customFormat(for: q), format.responseMode == .typed {
            isCorrect = format.matchesText(userAnswer, acceptedAnswers: correct)
        } else {
            let normalizedAnswer = userAnswer
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            isCorrect = correct.contains {
                $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalizedAnswer
            }
        }
        recordSubmittedAnswer(isCorrect,
                              key: key,
                              question: q,
                              studentAnswer: userAnswer,
                              correctAnswers: correct)
    }

    private func customFormat(for question: Question) -> CustomQuestionFormat? {
        guard let id = question.customFormatID else { return nil }
        return data?.customQuestionFormats?.first { $0.id == id }
    }

    private func recordSubmittedAnswer(_ isCorrect: Bool,
                                       key: String,
                                       question: Question,
                                       studentAnswer: String,
                                       correctAnswers: [String]) {
        Analytics.shared.track("question_answered", [
            "correct": isCorrect,
            "type": question.type.first ?? "unknown",
            "seconds": lap()
        ])

        if cramMode && !isCorrect {
            cramWrongCounts[key, default: 0] += 1
            questions.append((key, question))
        } else {
            results.append(QuizResult(
                question: key,
                userAnswer: studentAnswer,
                correctAnswers: correctAnswers,
                isCorrect: isCorrect,
                type: question.type
            ))
        }

        userAnswer = ""
        selectedChoice = ""
        userPlacements = [:]
        currentIndex += 1
        finishQuizIfNeeded()
    }
    
    private func skipCurrentQuestion() {
        userAnswer = ""
        selectedChoice = ""
        userPlacements = [:]
        
        currentIndex += 1
        
        if currentIndex >= questions.count {
            quizActive = false
            quizFinished = true
        }
    }
    
    private func finishQuizIfNeeded() {
        guard currentIndex >= questions.count else {
            return
        }
        
        quizActive = false
        quizFinished = true
        
        guard !results.isEmpty else {
            return
        }
        
        let correct =
        results.filter(\.isCorrect).count
        
        let total =
        results.count
        
        let score =
        Double(correct) / Double(total)
        
        let earned =
        max(
            1,
            Int(
                (score * 100)
                    .rounded()
            )
        )
        Analytics.shared.track("quiz_complete", [
            "score": Int((score * 100).rounded()), "correct": correct, "total": total,
            "seconds": Int(Date().timeIntervalSince(quizStartedAt)),
            "exam_lock": cramMode, "wlp": wlpMode, "points": earned
        ])
        addQuizPoints(earned)
        if countsForClassKit, let deck = selectedFile?.lastPathComponent {
            // NEW: remember what was missed so Teach Me can offer it from the library
            let missedKeys = Array(Set(
                results
                    .filter { !$0.isCorrect || cramWrongCounts[$0.question, default: 0] > 0 }
                    .map(\.question)
            ))
            UserDefaults.standard.set(missedKeys, forKey: "teachMeMissed-\(deck)")

            var outcomes: [String: Bool] = [:]
            for r in results {
                // Exam Lock re-asks wrong ones, so a wrong count means it wasn't first try
                let firstTry = r.isCorrect && cramWrongCounts[r.question, default: 0] == 0
                outcomes[r.question] = (outcomes[r.question] ?? true) && firstTry
            }
            SRSStore.shared.record(deck: deck, outcomes: outcomes)
        }
    }
    

    
    private func peekReuseFlag(_ raw: Data) -> Bool {
        let obj = try? JSONSerialization.jsonObject(with: raw) as? [String: Any]
        return obj?["reuseanswers"] as? Bool ?? false
    }

    /// Options for a multiple choice question. If the quiz has "reuse answers"
    /// on, the wrong answers come from the other 2choice questions' correct answers.
    func choiceOptions(for q: Question, key: String) -> [String] {
        func clean(_ items: [String]?) -> [String] {
            (items ?? []).flatMap { item in
                item.split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            }
            .filter { !$0.isEmpty }
        }

        let correct = clean(q.checkanswers)
        guard reuseAnswers, let all = data?.questions else {
            return correct + clean(q.wronganswers)
        }

        var seen = Set(correct.map { $0.lowercased() })
        var pool: [String] = []

        for (otherKey, other) in all.sorted(by: { $0.key < $1.key })
        where otherKey != key && other.type.contains("2choice") {
            for answer in clean(other.checkanswers) where seen.insert(answer.lowercased()).inserted {
                pool.append(answer)
            }
        }

        // Stable while the quiz is running, reshuffled each time you start a quiz.
        let keyHash = key.unicodeScalars.reduce(UInt64(5381)) { ($0 &* 33) &+ UInt64($1.value) }
        var rng = SeededGenerator(state: reuseSeed &+ keyHash)
        let wrongs = Array(pool.shuffled(using: &rng).prefix(3))

        // Fall back to the typed wrong answers if there aren't enough other questions.
        return correct + (wrongs.isEmpty ? clean(q.wronganswers) : wrongs)
    }
    
    // MARK: Groups
    @Published var fullQuestions: [(String, Question)] = []
    @Published var skippedGroups: Set<String> = []
    @Published var resultsPerGroup = false

    var sourceQuestions: [(String, Question)] {
        fullQuestions.isEmpty ? questions : fullQuestions
    }

    func groupName(of q: Question) -> String {
        (q.group ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var hasGroups: Bool {
        sourceQuestions.contains { !groupName(of: $0.1).isEmpty }
    }

    /// Named groups sorted naturally, "Ungrouped" ("") last.
    var availableGroups: [String] {
        Array(Set(sourceQuestions.map { groupName(of: $0.1) })).sorted { a, b in
            if a.isEmpty != b.isEmpty { return b.isEmpty }
            return a.localizedStandardCompare(b) == .orderedAscending
        }
    }

    func count(in group: String) -> Int {
        sourceQuestions.filter { groupName(of: $0.1) == group }.count
    }

    var selectedQuestionCount: Int {
        hasGroups
        ? sourceQuestions.filter { !skippedGroups.contains(groupName(of: $0.1)) }.count
        : sourceQuestions.count
    }

    func startGroupedQuiz() {
        if fullQuestions.isEmpty { fullQuestions = questions }

        questions = hasGroups
        ? fullQuestions.filter { !skippedGroups.contains(groupName(of: $0.1)) }
        : fullQuestions

        startQuiz()

        // Keep each group together (stable, so shuffling still works inside a group)
        if hasGroups {
            let order = availableGroups
            questions = order.flatMap { g in
                questions.filter { groupName(of: $0.1) == g }
            }
        }
    }
    
}

// MARK: - WLP Mode (Whole Library Pull)

extension ShoquizViewModel {

    func startWLPQuiz() {
        let allFiles = collectAllLibraryFiles(in: Self.docs)

        var merged: [String: Question] = [:]

        for file in allFiles {
            guard let questions = try? questionsFromFile(file) else { continue }
            let deckPrefix = file.deletingPathExtension().lastPathComponent

            for (key, question) in questions {
                var uniqueKey = "\(deckPrefix) - \(key)"
                var suffix = 2
                while merged[uniqueKey] != nil {
                    uniqueKey = "\(deckPrefix) - \(key) (\(suffix))"
                    suffix += 1
                }
                merged[uniqueKey] = question
            }
        }

        guard !merged.isEmpty else { return }

        data = ShoquizData(questions: merged)
        bundleFolder = nil
        selectedFile = nil

        build()
        reset()
        wlpMode = true
    }

    func allLibraryFiles() -> [URL] {
        collectAllLibraryFiles(in: Self.docs)
    }

    private func collectAllLibraryFiles(in folder: URL) -> [URL] {
        var results: [URL] = []

        guard let items = try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.isDirectoryKey]
        ) else { return results }

        for url in items {
            let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            let lower = url.lastPathComponent.lowercased()

            if isDirectory {
                if lower.hasSuffix(".shoquizbundle") {
                    results.append(url)
                    continue
                }
                if lower == "recentlydeleted" || lower == "archive" || url.lastPathComponent.hasPrefix(".") {
                    continue
                }
                results.append(contentsOf: collectAllLibraryFiles(in: url))
                continue
            }

            let ext = url.pathExtension.lowercased()
            if ["shoquizstudent", "shoquizstudentn", "shoquiz", "shobun", "shoquizn", "apkg"].contains(ext) {
                results.append(url)
            }
        }

        return results
    }

    private func questionsFromFile(_ url: URL) throws -> [String: Question] {
        let ext = url.pathExtension.lowercased()

        switch ext {
        case "shoquiz", "shoquizn", "shoquizstudent", "shoquizstudentn":
            let raw = try Data(contentsOf: url)
            return try JSONDecoder().decode(ShoquizData.self, from: raw).questions

        case "shoquizbundle":
            let infoData = try Data(contentsOf: url.appendingPathComponent("info"))
            let info = try JSONDecoder().decode(BundleInfo.self, from: infoData)
            let quizData = try Data(contentsOf: url.appendingPathComponent(info.file))
            return try JSONDecoder().decode(ShoquizData.self, from: quizData).questions

        case "shobun":
            let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
            try ZipSupport.unzip(url, to: temp)
            let items = try FileManager.default.contentsOfDirectory(at: temp, includingPropertiesForKeys: nil)
            guard let bundle = items.first(where: { $0.pathExtension == "shoquizbundle" }) else {
                throw NSError(domain: "ShoquizWLP", code: 10)
            }
            return try questionsFromFile(bundle)

        case "apkg":
            return try questionsFromAPKG(url)

        default:
            throw NSError(domain: "ShoquizWLP", code: 11)
        }
    }

    private func questionsFromAPKG(_ url: URL) throws -> [String: Question] {
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("ShoquizWLP-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        try ZipSupport.unzip(url, to: temp)
        
        let anki21 = temp.appendingPathComponent("collection.anki21")
        let anki2 = temp.appendingPathComponent("collection.anki2")

        let databaseURL: URL
        if FileManager.default.fileExists(atPath: anki21.path) {
            databaseURL = anki21
        } else if FileManager.default.fileExists(atPath: anki2.path) {
            databaseURL = anki2
        } else {
            throw NSError(domain: "ShoquizWLP", code: 12)
        }

        let notes = try loadAnkiNotes(databaseURL: databaseURL)
        guard !notes.isEmpty else { return [:] }

        var questions: [String: Question] = [:]
        for (index, note) in notes.enumerated() {
            guard !note.fields.isEmpty else { continue }
            let front = stripHTML(note.fields[0])
            guard !front.isEmpty else { continue }
            let back = note.fields.count > 1 ? stripHTML(note.fields[1]) : ""

            questions["Anki \(index + 1)"] = Question(
                type: ["typed"],
                prompts: [front],
                bun: nil,
                answers: [back],
                checkanswers: nil,
                wronganswers: nil
            )
        }
        return questions
    }

    // MARK: Subject Quiz

    @available(iOS 16.0, *)
    func startSubjectQuiz(subject: String) async -> Bool {
        let trimmedSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSubject.isEmpty else { return false }

        let allFiles = collectAllLibraryFiles(in: Self.docs)

        var merged: [String: Question] = [:]

        for file in allFiles {
            guard let questions = try? questionsFromFile(file) else { continue }
            let deckPrefix = file.deletingPathExtension().lastPathComponent

            for (key, question) in questions {
                var uniqueKey = "\(deckPrefix) - \(key)"
                var suffix = 2
                while merged[uniqueKey] != nil {
                    uniqueKey = "\(deckPrefix) - \(key) (\(suffix))"
                    suffix += 1
                }
                merged[uniqueKey] = question
            }
        }

        guard !merged.isEmpty else { return false }

        let candidates: [(key: String, prompt: String)] = merged.map { key, question in
            (key: key, prompt: question.prompts.first ?? key)
        }

        guard
            let selectedKeys = await SubjectQuizAI.selectQuestions(
                subject: trimmedSubject,
                candidates: candidates
            ),
            !selectedKeys.isEmpty
        else {
            return false
        }

        var picked: [String: Question] = [:]
        for key in selectedKeys {
            if let question = merged[key] {
                picked[key] = question
            }
        }

        guard !picked.isEmpty else { return false }

        data = ShoquizData(questions: picked)
        bundleFolder = nil
        selectedFile = nil

        build()
        reset()
        wlpMode = true
        return true
    }
}

/// MARK: - App
#if !targetEnvironment(macCatalyst)
@main
#endif
struct ShoquizApp: App {
    @AppStorage("customAccentColor")
    private var customAccentColor: String = "system"

    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var carPlayVoiceStatus = CarPlayVoiceStatusCenter.shared

    init() {
        UNUserNotificationCenter.current().delegate = ShoquizNotificationDelegate.shared
        #if !targetEnvironment(macCatalyst)
        PhoneWatchSync.shared.start()
        #endif
    }
    var body: some Scene {
        
        
        WindowGroup {
            ContentView()
                .tint(Color.fromHex(customAccentColor))
                .onOpenURL { url in
                    guard url.scheme == "shoquiz", url.host == "openQuiz" else { return }
                    if let fileName = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                        .queryItems?.first(where: { $0.name == "file" })?.value {
                        NotificationCenter.default.post(
                            name: .shoquizOpenFile,
                            object: nil,
                            userInfo: ["fileName": fileName]
                        )
                    }
                }
                #if !targetEnvironment(macCatalyst)
                .overlay(alignment: .top) {
                    if #available(iOS 26.4, *),
                       carPlayVoiceStatus.isConnected,
                       carPlayVoiceStatus.isSessionActive {
                        CarPlayVoiceStatusBanner(status: carPlayVoiceStatus)
                    }
                }
                #endif
        }
    }
}

#if targetEnvironment(macCatalyst)

@available(iOS 16.0, *)
struct ShoquizMacApp: App {
    @AppStorage("customAccentColor") private var customAccentColor: String = "system"
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var vm = ShoquizViewModel()
    init() {
        UNUserNotificationCenter.current().delegate = ShoquizNotificationDelegate.shared
        MacLibraryFolder.startAccessing()
        AppBootstrap.once()
        ClassKitManager.shared.start()
    }

    var body: some Scene {
        
        // Main window: Maker + teacher tools
        WindowGroup {
            MacRootView(vm: vm)
                .tint(Color.fromHex(customAccentColor))
        }
        .commands {
            MacCommands()
        }

        // One window per quiz file (Finder double-click lands here)
        WindowGroup("Quiz", id: "quiz", for: URL.self) { $url in
            if let url {
                ContentView(standaloneFile: url)
                    .tint(Color.fromHex(customAccentColor))
            }
        }

        // Settings (⌘,)
        WindowGroup("Settings", id: "settings") {
            MacSettingsWindow()
                .tint(Color.fromHex(customAccentColor))
        }

#if DEBUG
        // Debug Me Everything (⇧⌘M, only reachable while DME is on)
        WindowGroup("Debug", id: "dme") {
            MacDebugWindow()
        }
#endif
    }
}

// Entry point on Mac: new window design on macOS 13+, old app otherwise.
@main
struct ShoquizLauncher {
    static func main() {
        if #available(iOS 16.0, *) {
            ShoquizMacApp.main()
        } else {
            ShoquizApp.main()
        }
    }
}

#endif
// MARK: - Library Open Mode

enum LibraryOpenMode: Identifiable {
    case quiz(URL)
    case study(URL)
    case voice(URL)
    case answerKey(URL)
    case teachMe(URL)

    var id: String {
        switch self {
        case .quiz(let url):
            return "quiz-\(url.path)"

        case .study(let url):
            return "study-\(url.path)"

        case .voice(let url):
            return "voice-\(url.path)"

        case .answerKey(let url):
            return "answerkey-\(url.path)"

        case .teachMe(let url):
            return "teachme-\(url.path)"
        }
    }
}

// MARK: - this thing

struct LibrarySearchableModifier: ViewModifier {
    @Binding var text: String
    var isEnabled: Bool

    func body(content: Content) -> some View {
        if isEnabled {
            if #available(iOS 26.0, *) {
                content
            } else {
                content.searchable(text: $text, prompt: "Search Library")
            }
        } else {
            content
        }
    }
}

private struct TabViewSearchableModifier: ViewModifier {
    @Binding var text: String
    var isEnabled: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled {
            content.searchable(text: $text)
        } else {
            content
        }
    }
}

// MARK: - Modifiers

private struct TagSheetsModifier: ViewModifier {
    @Binding var tagPickerFile: URL?
    @Binding var showTagManager: Bool
    @ObservedObject var vm: ShoquizViewModel

    func body(content: Content) -> some View {
        content
            .sheet(item: Binding(
                get: { tagPickerFile.map { IdentifiableURL(url: $0) } },
                set: { tagPickerFile = $0?.url }
            )) { wrapped in
                TagPickerView(file: wrapped.url) {
                    vm.loadFiles()
                }
            }
            .sheet(isPresented: $showTagManager) {
                TagManagerView {
                    vm.loadFiles()
                }
            }
    }
}
private struct ClassroomSheetsModifier: ViewModifier {
    @ObservedObject var classroom: ClassroomClient
    @Binding var hostQuiz: LoadedQuiz?
    let displayName: String

    func body(content: Content) -> some View {
        content
            .onAppear { classroom.startListening(name: displayName) }
            .onChange(of: displayName) { classroom.startListening(name: $0) }
            .alert(item: $classroom.invite) { inv in
                Alert(
                    title: Text("Join class?"),
                    message: Text("\(inv.hostName) invited you to \"\(inv.title)\""),
                    primaryButton: .default(Text("Join")) { classroom.accept() },
                    secondaryButton: .cancel(Text("Decline")) { classroom.decline() }
                )
            }
            .fullScreenCover(isPresented: Binding(
                get: { classroom.inClass },
                set: { if !$0 { classroom.leave() } }
            )) {
                ClassroomPlayView(client: classroom)
            }
            .background(
                Color.clear.fullScreenCover(isPresented: Binding(
                    get: { hostQuiz != nil },
                    set: { if !$0 { hostQuiz = nil } }
                )) {
                    if let q = hostQuiz {
                        ClassroomHostView(quiz: q, hostName: displayName)
                    }
                }
            )
    }
}
// Bundles all Projects-related presentation (New/Rename alerts + the
// full-screen board) into one modifier so the huge modifier chain on
// libraryNavigationContent stays small enough for the type checker.
private struct ProjectSheetsModifier: ViewModifier {
    @Binding var showNewProjectAlert: Bool
    @Binding var newProjectName: String
    @Binding var renameProjectTarget: URL?
    @Binding var renameProjectName: String
    @Binding var openProject: URL?

    @ObservedObject var vm: ShoquizViewModel
    let openInQuiz: (URL) -> Void
    let openInStudy: (URL) -> Void
    let onProjectsChanged: () -> Void

    func body(content: Content) -> some View {
        content
            .alert("New Project", isPresented: $showNewProjectAlert) {
                TextField("Project Name", text: $newProjectName)
                Button("Cancel", role: .cancel) {}
                Button("Create") {
                    _ = ProjectStore.createProject(named: newProjectName)
                    onProjectsChanged()
                }
            } message: {
                Text("Give your project a name.")
            }
            .alert(
                "Rename Project",
                isPresented: Binding(
                    get: { renameProjectTarget != nil },
                    set: { if !$0 { renameProjectTarget = nil } }
                )
            ) {
                TextField("Project Name", text: $renameProjectName)
                Button("Cancel", role: .cancel) { renameProjectTarget = nil }
                Button("Rename") {
                    if let folder = renameProjectTarget {
                        var meta = ProjectStore.meta(for: folder)
                        meta.name = renameProjectName
                        ProjectStore.save(meta, to: folder)
                    }
                    renameProjectTarget = nil
                    onProjectsChanged()
                }
            }
            .fullScreenCover(item: Binding(
                get: { openProject.map { IdentifiableURL(url: $0) } },
                set: { openProject = $0?.url }
            )) { wrapped in
                ProjectBoardView(
                    folder: wrapped.url,
                    vm: vm,
                    openInQuiz: openInQuiz,
                    openInStudy: openInStudy
                )
            }
    }
}

private struct LibraryToolbarModifier: ViewModifier {
    @Binding var showStore: Bool
    @Binding var showOnlineQuizzes: Bool
    let webQuizzesEnabled: Bool
    @Binding var showStats: Bool
    @Binding var showmember: Bool
    @Binding var showSettings: Bool
    @Binding var showImporter: Bool

    let refreshintoolbar: Bool
    let AB: Bool
    let relayout: Bool
    let worksheetscanlibrary: Bool
    let debugFakeMembership: Bool
    let showGearVariant: Bool
    let apkg: Bool
    let storey: Bool
    let glassyscan: Bool
    let glassyanki: Bool
    let libraryMode: LibraryMode



    @ObservedObject var vm: ShoquizViewModel
    
    @ObservedObject private var store = StoreManager.shared

    func body(content: Content) -> some View {
        if libraryMode == .simple {
            // MARK: Simple Mode — just a gear so a grown-up can switch back
            content.toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .font(.title3)
                    }
                    .buttonStyle(.borderless)
                }
            }
        } else if #available(iOS 16.0, *) {

            content.toolbar {
                if webQuizzesEnabled {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showOnlineQuizzes = true
                    } label: {
                        Image(systemName: "globe")
                            .font(.title3)
                    }
                    .accessibilityLabel("Online Quizzes")
                }
                }
                if storey {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button {
                            showStore = true
                        } label: {
                            Image(systemName: "cart.fill")
                                .font(.title3)
                        }
                        .modifier(StoreButtonStyleModifier())
                    }
                }

                ToolbarItem(placement: .navigationBarLeading) {
                    if refreshintoolbar && AB {
                        Button {
                            vm.loadFiles()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.title3)
                        }
                        .buttonStyle(.borderless)
                    }
                }

                ToolbarItem(placement: .navigationBarTrailing) {
                    if !relayout {
                        Button {
                            showStats = true
                        } label: {
                            Image(systemName: "chart.bar.fill")
                                .font(.title3)
                        }
                        .buttonStyle(.borderless)
                    }
                }

                ToolbarItem(placement: .navigationBarTrailing) {
                    if #available(iOS 16.0, *), ShoquizAI.isAvailable, relayout, AB, worksheetscanlibrary, !glassyscan {
                        NavigationLink {
                            WorksheetScannerView()
                        } label: {
                            Image(systemName: "document.viewfinder.fill")
                                .font(.title3)
                        }
                        .buttonStyle(.borderless)
                    }
                    if #available(iOS 16.0, *), ShoquizAI.isAvailable, relayout, AB, worksheetscanlibrary, glassyscan {
                        NavigationLink {
                            WorksheetScannerView()
                        } label: {
                            Image(systemName: "document.viewfinder.fill")
                                .font(.title3)
                        }
                        .shoquizGlassProminentButtonStyle()
                    }
                }

                ToolbarItem(placement: .navigationBarTrailing) {
                    if !relayout &&
                        (debugFakeMembership || store.isPlus) {

                        Button {
                            showmember = true
                        } label: {
                            if #available(iOS 17.0, *) {
                                Image(systemName: "medal.fill")
                                    .font(.title3)
                            } else {
                                Image("medal.fill")
                                    .font(.title3)
                            }
                        }
                        .buttonStyle(.borderless)
                    }

                    if relayout, apkg, !glassyscan {
                        Button {
                            showImporter = true
                        } label: {
                            Image(systemName: "folder.fill")
                                .font(.title3)
                        }
                        .buttonStyle(.borderless)
                    }

                    if #available(iOS 26.0, *), relayout, apkg, glassyanki {
                        Button {
                            showImporter = true
                        } label: {
                            Image(systemName: "folder.fill")
                                .font(.title3)
                        }
                        .buttonStyle(.glassProminent)
                    }
                }
                if #available(iOS 26.0, *) {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button {
                            showSettings = true
                        } label: {
                            Image(
                                systemName: (AB && showGearVariant)
                                    ? "gearshape.fill"
                                    : "switch.2"
                            )
                            .font(.title3)
                        }
                        .buttonStyle(.borderless)
                    }
                } else {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button {
                            showSettings = true
                        } label: {
                            Image(systemName: "gearshape.fill")
                                .font(.title3)
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
        } else {
            // MARK: iOS 15 — just Settings + File Picker
            content.toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .font(.title3)
                    }
                    .buttonStyle(.borderless)
                }

                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showImporter = true
                    } label: {
                        Image(systemName: "folder.fill")
                            .font(.title3)
                    }
                    .buttonStyle(.borderless)
                }
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        vm.loadFiles()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.title3)
                    }
                    .buttonStyle(.borderless)
                }

          //      ToolbarItem(placement: .navigationBarTrailing) {
            //        Button {
                //          showmember = true
                  //  } label: {
                    //    Image("medal.fill")
                      //      .font(.title3)
                   // }
                   // .buttonStyle(.borderless)
               // }
            }
        }
    }
}

private struct StoreButtonStyleModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.buttonStyle(.glassProminent)
        } else {
            content.buttonStyle(.borderless)
        }
    }
}

// MARK: - Onboarding


struct IOS15WelcomeOnboardingView: View {
    let onFinish: () -> Void

    @State private var page = 0

    private let basePages: [(icon: String, title: String, message: String)] = [
        (
            "sparkles",
            "Welcome to Shoquiz",
            "Thanks for using Shoquiz on iOS 15. A few things work a little differently here, so let's walk through them."
        ),
        (
            "doc.plaintext",
            "How to use the app",
            "When you open a Quiz or Study, a new Tab will show up. The Tab will disappear when you are done using it."
        ),
        (
            "gift.fill",
            "Shoquiz+ Is Free For You",
            "Since some newer features aren't available on iOS 15, we're unlocking all available Shoquiz+ perks for you at no cost. Enjoy!"
        ),
        (
            "iphone",
            "Shoquiz+ Is Free For You",
            "Paid Shoquiz+ will become paid if you update to an iOS version newer than iOS 15."
        )
    ]

    private var totalPages: Int {
#if targetEnvironment(macCatalyst)
        basePages.count
#else
        basePages.count + (ShoquizContainerExporter.isAvailable ? 1 : 0)
#endif
    }

    var body: some View {
        VStack {
            TabView(selection: $page) {
                ForEach(Array(basePages.enumerated()), id: \.offset) { index, content in
                    VStack(spacing: 20) {
                        Spacer()

                        Image(systemName: content.icon)
                            .font(.system(size: 64))
                            .foregroundStyle(Color.accentColor)

                        Text(content.title)
                            .font(.title.bold())
                            .multilineTextAlignment(.center)

                        Text(content.message)
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)

                        Spacer()
                        Spacer()
                    }
                    .tag(index)
                }

#if !targetEnvironment(macCatalyst)
                if ShoquizContainerExporter.isAvailable {
                    ShoquizContainerTransferOnboardingPage()
                        .tag(basePages.count)
                }
#endif
            }
            .tabViewStyle(.page(indexDisplayMode: .always))

            Button {
                if page < totalPages - 1 {
                    withAnimation {
                        page += 1
                    }
                } else {
                    onFinish()
                }
            } label: {
                Text(page < totalPages - 1 ? "Next" : "Get Started")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.horizontal, 40)
            .padding(.bottom, 24)
        }
    }
}

struct IOS16WelcomeOnboardingView: View {
    let onFinish: () -> Void

    @State private var page = 0
    @AppStorage("libraryMode") private var libraryModeRaw: String = LibraryMode.projects.rawValue

    private let pages: [(icon: String, title: String, message: String)] = [
        (
            "sparkles",
            "Welcome to Shoquiz",
            "Thanks for using Shoquiz. Let's walk through how to use the app"
        ),
        (
            "graduationcap.fill",
            "How to use the app",
            "When you open a Quiz or Study, a full screen View will show up. The View will disappear when you are done using it."
        )
    ]

    private var totalPages: Int { pages.count + 1 }

    var body: some View {
        VStack {
            TabView(selection: $page) {
                ForEach(Array(pages.enumerated()), id: \.offset) { index, content in
                    VStack(spacing: 20) {
                        Spacer()

                        Image(systemName: content.icon)
                            .font(.system(size: 64))
                            .foregroundStyle(Color.accentColor)

                        Text(content.title)
                            .font(.title.bold())
                            .multilineTextAlignment(.center)

                        Text(content.message)
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)

                        Spacer()
                        Spacer()
                    }
                    .tag(index)
                }

                OnboardingModePickerPage(selection: Binding(
                    get: { LibraryMode(rawValue: libraryModeRaw) ?? .normal },
                    set: { libraryModeRaw = $0.rawValue }
                ))
                .tag(pages.count)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))

            Button {
                if page < totalPages - 1 {
                    withAnimation {
                        page += 1
                    }
                } else {
                    onFinish()
                }
            } label: {
                Text(page < totalPages - 1 ? "Next" : "Get Started")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.horizontal, 40)
            .padding(.bottom, 24)
        }
    }
}


struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}



// MARK: - Group Recap

struct MissedLine: Identifiable {
    let id = UUID()
    let question: String
    let answer: String
}

struct GroupRecap: Identifiable {
    let id = UUID()
    let name: String
    let correct: Int
    let total: Int
    let missed: [MissedLine]
}

struct GroupRecapView: View {
    let recap: GroupRecap
    let onContinue: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Text(recap.name).font(.title2.bold())

            Text("\(recap.correct) / \(recap.total) correct")
                .font(.largeTitle.bold())

            if recap.missed.isEmpty {
                Text("Perfect! 🎉").font(.title3)
                Spacer()
            } else {
                List(recap.missed) { m in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(m.question).bold()
                        Text("Correct: \(m.answer)").foregroundStyle(.secondary)
                    }
                }
                .listStyle(.plain)
            }

            Button("Continue", action: onContinue)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .padding()
    }
}

// MARK: - ContentView

struct ContentView: View {
    
    

    
    // stufff
    
    let standaloneFile: URL?
    @State private var standaloneMode = 0   // 0 = quiz, 1 = study
    @StateObject private var classroom = ClassroomClient()
    @ObservedObject private var store = StoreManager.shared
#if !targetEnvironment(macCatalyst)
    @AppStorage(AppIconChoice.selectedIDStorageKey)
    private var currentIconID = AppIconChoice.id(forAlternateName: UIApplication.shared.alternateIconName)
    @StateObject private var classicKeyboard = OldOSKeyboardController()
#endif
    @State private var hostQuiz: LoadedQuiz?
    @AppStorage("displayName") private var myDisplayName = ""
    @State private var sendShareFile: URL?
    @State private var showStore = false
    @State private var showmember = false
    @State private var filepci = false
    @State private var showSettings = false
    @State private var showOnlineQuizzes = false
    @State private var showStats = false
    @State private var showRecentlyDeleted = false
    @State private var showExitConfirmation = false
    @State private var showDebugEverything = false
    @State private var showCorrectBurst = false
    @State private var wrongShake: CGFloat = 0
    @State private var cardTransition: AnyTransition = .asymmetric(
        insertion: .move(edge: .trailing).combined(with: .opacity),
        removal: .move(edge: .leading).combined(with: .opacity)
    )
    @State private var optionsAppeared = false
    
    // MARK: quizzy wizzzy
    
    @State private var showHTMLPreview = false
    @State private var showTeachMe = false
    @State private var groupRecap: GroupRecap? = nil
    
    @FocusState private var focus: QuizFocus?
    @State private var currentOptions: [String] = []
    @State private var digitBuffer = ""
    @State private var digitTask: Task<Void, Never>?
    
    private func isTextType(_ type: [String]) -> Bool {
        type.contains("explain") || type.contains("typed")
            || type.contains("blank") || type.contains("html")
    }

    private func selectOption(_ option: String) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.65)) {
            vm.userAnswer = option
        }
        if engagement { answerTapHaptic() }
    }

    private func handleQuizKey(isReturn: Bool, chars: String, modifiers: EventModifiers) -> Bool {
        guard vm.currentIndex < vm.questions.count else { return false }
        let q = vm.questions[vm.currentIndex].1
        guard !isTextType(q.type) else { return false }   // text types handle their own keys

        if isReturn {
            submitTapped()
            return true
        }

        guard modifiers.isDisjoint(with: [.command, .control, .option]),
              let ch = chars.first, ch.isASCII, ch.isNumber else { return false }

        let count = currentOptions.count
        guard count > 0 else { return true }

        digitTask?.cancel()
        var next = digitBuffer + String(ch)
        if next.hasPrefix("0") || (Int(next) ?? 0) > count { next = String(ch) }
        digitBuffer = next

        guard let n = Int(next), (1...count).contains(n) else {
            digitBuffer = ""
            return true
        }

        selectOption(currentOptions[n - 1])

        if n * 10 > count {
            digitBuffer = ""            // no longer number possible, done
        } else {
            digitTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 700_000_000)
                if !Task.isCancelled { digitBuffer = "" }
            }
        }
        return true
    }
    
    
    // MARK: Folders
    
    @State private var showNewFolderAlert = false
    @State private var newFolderName = ""
    @State private var renameFolderTarget: URL?
    @State private var renameFolderName = ""
    @State private var moveFileTarget: URL?
    
    // MARK: Projects Mode
    
    @State private var showNewProjectAlert = false
    @State private var newProjectName = ""
    @State private var openProject: URL?
    @State private var renameProjectTarget: URL?
    @State private var renameProjectName = ""
    @State private var projectsVersion: Int = 0
    
    // MARK: WLP Mode
    
    private static let wlpSentinelURL = URL(fileURLWithPath: "/wlp-mode")
    
    @State private var librarySearchText: String = ""
    @State private var menuFile: URL?
    @State private var shareFile: URL?
    @State private var activeMode: LibraryOpenMode?
    @State private var flippedCards: Set<String> = []
    @State private var expandedFile: URL?
    
    // MARK: Tag
    
    @State private var selectedTagFilter: QuizTag?
    @State private var tagPickerFile: URL?
    @State private var showTagManager: Bool = false
    
    
    @State private var quizShuffleSeed: UInt64 = .random(in: .min ... .max)

    private func shuffledOptions(_ raw: [String], prompt: String) -> [String] {
        let promptHash = prompt.unicodeScalars.reduce(UInt64(5381)) { ($0 &* 33) &+ UInt64($1.value) }
        var rng = SeededGenerator(
            state: quizShuffleSeed &+ promptHash &+ UInt64(vm.currentIndex) &* 7919
        )
        return raw.shuffled(using: &rng)
    }
    
    // MARK: Subject Quiz
    
    @State private var showSubjectQuizPicker = false
    @State private var isGeneratingSubjectQuiz = false
    @State private var subjectQuizFailed = false
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @AppStorage("explanationunsup")
    private var explanationunsup: Bool = false
    @AppStorage("debugFakeMembership")
    private var debugFakeMembership: Bool = false
    @AppStorage("piracy")
    private var piracy: Bool = false
    @AppStorage("libraryMode") private var libraryModeRaw: String = LibraryMode.projects.rawValue
    private var libraryMode: LibraryMode {
        LibraryMode(rawValue: libraryModeRaw) ?? .projects
    }
    private var libraryModeBinding: Binding<LibraryMode> {
        Binding(
            get: { libraryMode },
            set: { libraryModeRaw = $0.rawValue }
        )
    }
    
    private var simpleMode: Bool { libraryMode == .simple }
    private var projectsMode: Bool { libraryMode == .projects }
    private var teacherMode: Bool { libraryMode == .teacher }
    private var cleanMode: Bool { libraryMode == .clean }

    // Compact Settings-style rows use 30-point icons in a fixed 50-point cell.
    private var rowIconSize: CGFloat { usesCompactLibraryListDesign ? 30 : (cleanMode ? 36 : 60) }
    private var rowIconFont: Font { usesCompactLibraryListDesign ? .system(size: 18, weight: .medium) : (cleanMode ? .callout : .title2) }
    private var rowTitleFont: Font {
        usesCompactLibraryListDesign
            ? .custom("Helvetica Neue", size: 18, relativeTo: .body).weight(.bold)
            : (cleanMode ? .subheadline : .headline)
    }
    private var rowVPadding: CGFloat { usesCompactLibraryListDesign ? 0 : (cleanMode ? 2 : 6) }
    private var rowArtworkCornerRadius: CGFloat { usesCompactLibraryListDesign ? 6 : cardCornerRadius }
    
    @AppStorage("teacherShowAnswers") private var teacherShowAnswers: Bool = true
    
    @AppStorage("libraryBackground") private var libraryBackgroundRaw: String = "none"

    var libraryBackgroundActive: Bool {
        guard let preset = LibraryBackgroundPreset(rawValue: libraryBackgroundRaw),
              preset != .none else {
            return false
        }
        return isEffectivelyPlus && (preset != .stripes || usesClassicUI)
    }
    private var usesRegularWidthLibraryLayout: Bool {
        horizontalSizeClass == .regular
    }
    @AppStorage("apkg") private var apkg: Bool = false
    @AppStorage("storey") private var storey: Bool = false
    @AppStorage("webQuizzesEnabled") private var webQuizzesEnabled: Bool = true
    @AppStorage("glassyscan") private var glassyscan: Bool = false
    @AppStorage("glassyanki") private var glassyanki: Bool = false
    @AppStorage("AB")
    private var AB: Bool = true
    @AppStorage("AB_showGearVariant") private var showGearVariant: Bool = false
    @AppStorage("AB_worksheetscanlibrary") private var worksheetscanlibrary: Bool = false
    @AppStorage("AB_refreshintoolbar") private var refreshintoolbar: Bool = false
    @AppStorage("AB_makerredesign") private var makerredesign: Bool = false
    @AppStorage("AB_relayout") private var relayout: Bool = true
    @AppStorage("AB_engagement") private var engagement: Bool = false
    @AppStorage("AB_nonscroll") private var nonscroll: Bool = false
    @AppStorage("AB_symbolsplus") private var symbolsplus: Bool = false
    @AppStorage("AB_cardexpand") private var cardexpand: Bool = false
    @AppStorage("AB_cardexpandre") private var cardexpandre: Bool = false
    @AppStorage("AB_circlelist") private var circlelist: Bool = false
    @AppStorage("AB_toolbarassist") private var toolbarassist: Bool = false
    @AppStorage("AB_toolteacher") private var toolteacher: Bool = false
    @AppStorage("ab_liquidGlassFolderCards") private var liquidGlassFolderCards = false
    @AppStorage("AB_quizLibraryBackground") private var quizLibraryBackground: Bool = false
    
    
    // iOS 15 stuff
    var isEffectivelyPlus: Bool {
        #if targetEnvironment(macCatalyst)
        return true
        #else
        if #available(iOS 16.0, *) {
            return store.isPlus || debugFakeMembership || TrialManager.shared.isTrialActive
        } else {
            return true
        }
        #endif
    }
#if !targetEnvironment(macCatalyst)
    private var usesClassicUI: Bool {
        guard currentIconID == AppIconChoice.classicInterfaceID else { return false }
        // Plus users always get it. During the free promo, the free iOS 4 icon unlocks it too.
        return isEffectivelyPlus
            || (FreePromo.isActive && FreePromo.freeIconIDs.contains(currentIconID))
    }
#else
    private var usesClassicUI: Bool {
        false
    }
#endif
    private var usesCompactLibraryListDesign: Bool {
        usesClassicUI
    }
    @State private var showIOS15Onboarding = false
    @AppStorage("hasShowniOS15PlusFreeAlert") private var hasShowniOS15PlusFreeAlert = false
    @State private var showIOS16Onboarding = false
    @AppStorage("hasShowniOS16PlusFreeAlert") private var hasShowniOS16PlusFreeAlert = false
    @State private var showOnboarding = false
    @AppStorage("hasShownPlusFreeAlert") private var hasShownPlusFreeAlert = false
    @AppStorage("whatsNewLastSeenVersion") private var whatsNewLastSeen = ""
    @State private var showWelcome = false
    @State private var welcomeShowsTrial = false
    @ObservedObject private var trial = TrialManager.shared

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }
    @State private var showIOS15StudyQuizTabs = false
    @State private var showIOS15StudyTab = false
    @State private var showIOS15QuizTab = false
    
    // tag scroller
    @State private var tagFilterBarCollapsed: Bool = false
    @State private var lastLibraryScrollOffset: CGFloat = 0


    
    
    // card stuff
    
    
    @AppStorage("customAccentColor")
    
    private var customAccentColor: String = "system"
    
    private var cardColors: [Color] {
        
        var colors: [Color] = [
            
            .red,
            
                .orange,
            
                .yellow,
            
                .green,
            
                .mint,
            
                .teal,
            
                .cyan,
            
                .blue,
            
                .indigo,
            
                .purple,
            
                .pink,
            
                .brown
            
        ]
        
        if isEffectivelyPlus {
            colors.insert(
                Color.fromHex(customAccentColor),
                at: 0
            )
        }
        
        return colors
        
    }
    
    func colorKey(for file: URL) -> String {
        "quizColor-\(file.lastPathComponent)"
    }
    
    func colorForFile(_ file: URL) -> Color {
        let key = colorKey(for: file)
        
        if let index = UserDefaults.standard.object(forKey: key) as? Int,
           cardColors.indices.contains(index) {
            return cardColors[index]
        }
        
        let random = Int.random(in: cardColors.indices)
        UserDefaults.standard.set(random, forKey: key)
        
        return cardColors[random]
    }
    
    func secondaryColorKey(for file: URL) -> String {
        "quizColor2-\(file.lastPathComponent)"
    }
    
    func secondaryColorForFile(_ file: URL) -> Color {
        let key = secondaryColorKey(for: file)
        
        if let index = UserDefaults.standard.object(forKey: key) as? Int,
           index >= 0, index < cardColors.count {
            return cardColors[index]
        }
        
        let primaryKey = colorKey(for: file)
        let primaryIndex = UserDefaults.standard.object(forKey: primaryKey) as? Int
        ?? Int.random(in: 0..<cardColors.count)
        let next = (primaryIndex + 1) % cardColors.count
        
        UserDefaults.standard.set(next, forKey: key)
        return cardColors[next]
    }
    
    func cycleSecondaryColor(for file: URL) {
        let key = secondaryColorKey(for: file)
        
        let current = UserDefaults.standard.object(forKey: key) as? Int
        ?? cardColors.firstIndex(of: secondaryColorForFile(file))
        ?? 0
        
        let next = (current + 1) % cardColors.count
        
        UserDefaults.standard.set(next, forKey: key)
        
        vm.loadFiles()
    }
    
    func cardFill(for file: URL) -> AnyShapeStyle {
        let base = colorForFile(file)
        
        guard isEffectivelyPlus else {
            return AnyShapeStyle(base)
        }
        
        let secondary = secondaryColorForFile(file)
        
        return AnyShapeStyle(
            LinearGradient(
                colors: [base, secondary],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }
    
    func isUnshareable(_ file: URL) -> Bool {
        file.deletingPathExtension().lastPathComponent
            .hasSuffix("ㅤ")
    }
    
    func displayName(for file: URL) -> String {
        let name = file.deletingPathExtension().lastPathComponent
        guard name.hasSuffix("ㅤ") else { return name }
        return String(name.dropLast("ㅤ".count))
            .trimmingCharacters(in: .whitespaces)
    }
    
    func cycleColor(for file: URL) {
        let key = colorKey(for: file)
        
        let current =
        UserDefaults.standard.object(forKey: key) as? Int
        ?? Int.random(in: 0..<cardColors.count)
        
        let next = (current + 1) % cardColors.count
        
        UserDefaults.standard.set(next, forKey: key)
        
        vm.loadFiles()
    }
    
    enum CardSymbol {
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
    
    private var cardSymbols: [CardSymbol] {
        var symbols: [CardSymbol] = [
            .system("book.fill")
        ]
        
        if #available(iOS 26.1, *) {
            symbols.append(.system("radicand.squareroot"))
        } else {
            symbols.append(.custom("radicand.squareroot"))
        }
        
        symbols.append(.system("gamecontroller.fill"))
        
        if #available(iOS 17.0, *) {
            symbols.append(.system("apple.terminal.fill"))
        } else {
            symbols.append(.custom("apple.terminal.fill"))
        }
        
        symbols.append(contentsOf: [
            .system("atom"),
            .system("music.note"),
            .system("sparkles")
        ])
        
        if (isEffectivelyPlus) { // && symbolsplus {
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
        }
        if (isEffectivelyPlus) {
            if #available(iOS 17.0, *) {
                symbols.append(.system("figure"))
                symbols.append(.system("figure.2"))
            } else {
                symbols.append(.custom("figure"))
                symbols.append(.custom("figure.2"))
            }
        }
        if (isEffectivelyPlus)  {
            symbols.append(contentsOf: [
                .system("keyboard.fill"),
                .system("printer.fill"),
                .system("desktopcomputer"),
                .system("laptopcomputer")
            ])
            
        }
        
        return symbols
    }
    
    private let gridColumns = [
        GridItem(.adaptive(minimum: 110, maximum: 140), spacing: 12)
    ]
    
    // MARK: Compact Settings-style rows
    
    private struct LibraryRowCardStyle: ViewModifier {
        let isCompact: Bool

        func body(content: Content) -> some View {
            if isCompact {
                content
                    .contentShape(RoundedRectangle(cornerRadius: 8))
            } else {
                content.contentShape(Rectangle())
            }
        }
    }

    private enum LibrarySettingsSectionCellEdge: Equatable {
        case single
        case first
        case middle
        case last
    }

    private struct LibrarySettingsSectionCellShape: Shape {
        var edge: LibrarySettingsSectionCellEdge

        func path(in rect: CGRect) -> Path {
            let radius = min(10, min(rect.width / 2, rect.height / 2))
            let roundsTop = edge == .single || edge == .first
            let roundsBottom = edge == .single || edge == .last
            var path = Path()

            path.move(to: CGPoint(x: rect.minX + (roundsTop ? radius : 0), y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - (roundsTop ? radius : 0), y: rect.minY))
            if roundsTop {
                path.addQuadCurve(
                    to: CGPoint(x: rect.maxX, y: rect.minY + radius),
                    control: CGPoint(x: rect.maxX, y: rect.minY)
                )
            } else {
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            }

            if roundsBottom {
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - radius))
                path.addQuadCurve(
                    to: CGPoint(x: rect.maxX - radius, y: rect.maxY),
                    control: CGPoint(x: rect.maxX, y: rect.maxY)
                )
            } else {
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            }

            path.addLine(to: CGPoint(x: rect.minX + (roundsBottom ? radius : 0), y: rect.maxY))
            if roundsBottom {
                path.addQuadCurve(
                    to: CGPoint(x: rect.minX, y: rect.maxY - radius),
                    control: CGPoint(x: rect.minX, y: rect.maxY)
                )
            } else {
                path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            }

            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + (roundsTop ? radius : 0)))
            if roundsTop {
                path.addQuadCurve(
                    to: CGPoint(x: rect.minX + radius, y: rect.minY),
                    control: CGPoint(x: rect.minX, y: rect.minY)
                )
            }

            path.closeSubpath()
            return path
        }
    }
    
    private struct LibraryRowListStyle: ViewModifier {
        let isCompact: Bool
        var edge: LibrarySettingsSectionCellEdge

        func body(content: Content) -> some View {
            if isCompact {
                content
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                    .background {
                        LibrarySettingsSectionCellShape(edge: edge)
                            .fill(Color.white)
                            .overlay {
                                LibrarySettingsSectionCellShape(edge: edge)
                                    .stroke(
                                        Color(red: 171.0 / 255.0, green: 171.0 / 255.0, blue: 171.0 / 255.0),
                                        lineWidth: 1.25
                                    )
                            }
                    }
                    .contentShape(LibrarySettingsSectionCellShape(edge: edge))
                    .listRowInsets(EdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 12))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            } else {
                content
            }
        }
    }

    private struct LibraryListPresentationStyle: ViewModifier {
        let isCompact: Bool
        let usesRegularWidthLayout: Bool

        @ViewBuilder
        func body(content: Content) -> some View {
            if isCompact {
                if #available(iOS 17.0, *) {
                    content
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                        .listSectionSpacing(25)
                        .listSectionSeparator(.hidden)
                        .background {
                            if !usesRegularWidthLayout {
                                LibraryStripesBackground()
                            }
                        }
                } else if #available(iOS 16.0, *) {
                    content
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                        .background {
                            if !usesRegularWidthLayout {
                                LibraryStripesBackground()
                            }
                        }
                } else {
                    content
                        .listStyle(.plain)
                        .background {
                            if !usesRegularWidthLayout {
                                LibraryStripesBackground()
                            }
                        }
                }
            } else {
                content
            }
        }
    }

    private struct LibraryStripesBackground: View {
        var body: some View {
            GeometryReader { geometry in
                Image("IOS4Stripes")
                    .resizable()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
            }
            .ignoresSafeArea()
        }
    }

    private var includesSubjectQuizLibraryRow: Bool {
        if #available(iOS 26.0, *) {
            return !cleanMode
        }
        return false
    }

    private var quickAccessLibraryRowCount: Int {
        1
            + (includesSubjectQuizLibraryRow ? 1 : 0)
            + (vm.currentFolder == ArchiveStore.folderURL ? 0 : 1)
    }

    private func librarySettingsSectionEdge(at index: Int, count: Int) -> LibrarySettingsSectionCellEdge {
        guard count > 1 else { return .single }
        if index == 0 { return .first }
        if index == count - 1 { return .last }
        return .middle
    }

    private func styledLibraryListRow<Content: View>(
        _ content: Content,
        edge: LibrarySettingsSectionCellEdge = .single
    ) -> some View {
        content.modifier(LibraryRowListStyle(isCompact: usesCompactLibraryListDesign, edge: edge))
    }

    @ViewBuilder
    private func libraryListSectionHeader(_ title: String) -> some View {
        if usesCompactLibraryListDesign {
            HStack {
                Text(title)
                    .font(.custom("Helvetica Neue", size: 17, relativeTo: .body).weight(.bold))
                    .foregroundStyle(Color(red: 76.0 / 255.0, green: 86.0 / 255.0, blue: 108.0 / 255.0))
                    .shadow(color: .white.opacity(0.9), radius: 0, x: 0, y: 0.9)
                Spacer()
            }
            .textCase(nil)
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 4)
        } else {
            Text(title)
        }
    }
    
    // MARK: iOS 15 fallback tabs
    //
    // On iOS 16+, Study and Quiz are reached from the Library's
    // confirmation dialog via `activeMode` + `.fullScreenCover(item:)`.
    // `.fullScreenCover(item:)` crashes on iOS 15, so instead of hiding
    // its trigger there, iOS 15 doesn't get that mechanism at all —
    // it gets these two as ordinary tabs, reusing the same underlying
    // `studyContent` / `quiz` views.
    
    var studyTab: some View {
        NavigationView {
            studyContent
                .navigationTitle(vm.selectedFile.map(displayName(for:)) ?? "Study")
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Done") {
                            showIOS15StudyTab = false
                            tab = 0
                        }
                    }
                }
        }
        .navigationViewStyle(.stack)
    }
    
    var quizTab: some View {
        NavigationView {
            quiz
                .navigationTitle(
                    vm.wlpMode
                    ? "All Quizzes"
                    : (vm.selectedFile.map(displayName(for:)) ?? "Quiz")
                )
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                               ToolbarItem(placement: .navigationBarTrailing) {
                                   Button("Done") {
                                       showIOS15QuizTab = false
                                       vm.wlpMode = false
                                       vm.reset()
                                       tab = 0
                                   }
                               }
                           }
        }
        .navigationViewStyle(.stack)
    }
    
    // MARK: WLP Library Card
    
    @ViewBuilder
    private var wlpLibraryCard: some View {
        Button {
            vm.startWLPQuiz()
            guard vm.data != nil else { return }
            showIOS15QuizTab = true
            if #available(iOS 16.0, *) {
                activeMode = .quiz(Self.wlpSentinelURL)
            } else {
                tab = 2
            }
        } label: {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(
                        LinearGradient(
                            colors: [.purple, .indigo],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(height: 60)
                    .frame(maxWidth: .infinity)
                    .modifier(IOS4LibraryArtworkStyle(isEnabled: usesClassicUI, cornerRadius: 12))
                    .overlay {
                        Image(systemName: "infinity")
                            .font(.title3)
                            .foregroundStyle(.white)
                    }
                
                VStack(spacing: 1) {
                    Text("All Quizzes")
                        .font(.subheadline)
                        .lineLimit(1)
                    
                }
            }
            .padding(10)
            .modifier(FolderCardBackground(useGlass: liquidGlassFolderCards, isClassic: usesClassicUI))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(IOS4LibraryCardButtonStyle(isEnabled: usesClassicUI))
    }
    
    @ViewBuilder
    private var wlpLibraryRow: some View {
        Button {
            vm.startWLPQuiz()
            guard vm.data != nil else { return }
            showIOS15QuizTab = true
            if #available(iOS 16.0, *) {
                activeMode = .quiz(Self.wlpSentinelURL)
            } else {
                tab = 2
            }
        } label: {
            
            HStack(spacing: usesCompactLibraryListDesign ? 8 : 16) {
                RoundedRectangle(cornerRadius: rowArtworkCornerRadius)
                .fill(
                    LinearGradient(
                        colors: [.purple, .indigo],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: rowIconSize, height: rowIconSize)
                .modifier(IOS4LibraryArtworkStyle(isEnabled: usesCompactLibraryListDesign, cornerRadius: rowArtworkCornerRadius))
                .overlay {
                    Image(systemName: "infinity")
                        .font(rowIconFont)
                        .foregroundStyle(.white)
                }
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("All")
                        .font(rowTitleFont)
                    
                    if !usesCompactLibraryListDesign {
                        Text("Pulls from your entire library")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, rowVPadding)
            .modifier(LibraryRowCardStyle(isCompact: usesCompactLibraryListDesign))
        }
        .buttonStyle(IOS4LibraryCardButtonStyle(isEnabled: usesCompactLibraryListDesign))
    }
    
    
    // MARK: Subject Quiz Library Entry
    
    @ViewBuilder
    private var subjectQuizLibraryCard: some View {
        Button {
            showSubjectQuizPicker = true
        } label: {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(
                        LinearGradient(
                            colors: [.pink, .orange],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(height: 60)
                    .frame(maxWidth: .infinity)
                    .modifier(IOS4LibraryArtworkStyle(isEnabled: usesClassicUI, cornerRadius: 12))
                    .overlay {
                        Image(systemName: "sparkle.magnifyingglass")
                            .font(.title3)
                            .foregroundStyle(.white)
                    }
                
                Text("Subject Quiz")
                    .font(.subheadline)
                    .lineLimit(1)
            }
            .padding(10)
            .modifier(FolderCardBackground(useGlass: liquidGlassFolderCards, isClassic: usesClassicUI))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(IOS4LibraryCardButtonStyle(isEnabled: usesClassicUI))
    }
    
    @ViewBuilder
    private var subjectQuizLibraryRow: some View {
        Button {
            showSubjectQuizPicker = true
        } label: {
            HStack(spacing: usesCompactLibraryListDesign ? 8 : 16) {
                RoundedRectangle(cornerRadius: rowArtworkCornerRadius)
                    .fill(
                        LinearGradient(
                            colors: [.pink, .orange],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: rowIconSize, height: rowIconSize)
                    .modifier(IOS4LibraryArtworkStyle(isEnabled: usesCompactLibraryListDesign, cornerRadius: rowArtworkCornerRadius))
                    .overlay {
                        Image(systemName: "sparkle.magnifyingglass")
                            .font(rowIconFont)
                            .foregroundStyle(.white)
                    }
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("Subject Quiz")
                        .font(rowTitleFont)
                    
                    if !usesCompactLibraryListDesign {
                        Text("Give a topic, get a mini quiz")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, rowVPadding)
            .modifier(LibraryRowCardStyle(isCompact: usesCompactLibraryListDesign))
        }
        .buttonStyle(IOS4LibraryCardButtonStyle(isEnabled: usesCompactLibraryListDesign))
    }
    
    private func beginSubjectQuiz(subject: String) {
        guard #available(iOS 16.0, *), ShoquizAI.isAvailable else { return }
        isGeneratingSubjectQuiz = true
        
        Task {
            let success = await vm.startSubjectQuiz(subject: subject)
            isGeneratingSubjectQuiz = false
            
            if success, vm.data != nil {
                activeMode = .quiz(Self.wlpSentinelURL)
            } else {
                subjectQuizFailed = true
            }
        }
    }
    
    // MARK: Archive Library Entry
    
    @ViewBuilder
    private var archiveLibraryCard: some View {
        Button {
            vm.navigateToFolder(ArchiveStore.folderURL)
        } label: {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.secondary.opacity(0.25))
                    .frame(height: 60)
                    .frame(maxWidth: .infinity)
                    .modifier(IOS4LibraryArtworkStyle(isEnabled: usesClassicUI, cornerRadius: 12))
                    .overlay {
                        Image(systemName: "archivebox.fill")
                            .font(.title3)
                            .foregroundStyle(.primary)
                    }
                
                Text("Archive")
                    .font(.subheadline)
                    .lineLimit(1)
            }
            .padding(10)
            .modifier(FolderCardBackground(useGlass: liquidGlassFolderCards, isClassic: usesClassicUI))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(IOS4LibraryCardButtonStyle(isEnabled: usesClassicUI))
    }
    
    @ViewBuilder
    private var archiveLibraryRow: some View {
        Button {
            vm.navigateToFolder(ArchiveStore.folderURL)
        } label: {
            HStack(spacing: usesCompactLibraryListDesign ? 8 : 16) {
                RoundedRectangle(cornerRadius: rowArtworkCornerRadius)
                    .fill(Color.secondary.opacity(0.25))
                    .frame(width: rowIconSize, height: rowIconSize)
                    .modifier(IOS4LibraryArtworkStyle(isEnabled: usesCompactLibraryListDesign, cornerRadius: rowArtworkCornerRadius))
                    .overlay {
                        Image(systemName: "archivebox.fill")
                            .font(rowIconFont)
                            .foregroundStyle(.primary)
                    }

                Text("Archive")
                    .font(rowTitleFont)
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, rowVPadding)
            .modifier(LibraryRowCardStyle(isCompact: usesCompactLibraryListDesign))
        }
        .buttonStyle(IOS4LibraryCardButtonStyle(isEnabled: usesCompactLibraryListDesign))
    }
    
    
    
    @ViewBuilder
    private func fileGridCard(_ file: URL) -> some View {
        VStack(spacing: 0) {
            Button {
                menuFile = file
            } label: {
                VStack(spacing: 6) {
                    ZStack(alignment: .topTrailing) {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(cardFill(for: file))
                            .frame(height: 60)
                            .frame(maxWidth: .infinity)
                            .modifier(IOS4LibraryArtworkStyle(isEnabled: usesClassicUI, cornerRadius: 12))
                            .overlay {
                                symbolForFile(file).image
                                    .font(.title3)
                                    .foregroundStyle(.white)
                            }
                        
                        if isPinned(file) {
                            Image(systemName: "pin.fill")
                                .font(.caption2)
                                .foregroundStyle(.white)
                                .padding(4)
                        }
                    }
                    
                    VStack(spacing: 1) {
                        Text(displayName(for: file))
                            .font(.subheadline)
                            .lineLimit(1)
                        
                        Text(file.pathExtension.uppercased())
                            .font(.caption2)
                            .foregroundStyle(.secondary)

                        if !cleanMode {
                            TagChipsRow(tags: QuizTagStore.tags(for: file))
                        }
                    }
                }
                .padding(10)
                .modifier(FolderCardBackground(useGlass: liquidGlassFolderCards, isClassic: usesClassicUI))
                .contentShape(RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(IOS4LibraryCardButtonStyle(isEnabled: usesClassicUI))
            .contextMenu {
                if !cardexpand {
                    Button {
                        cycleColor(for: file)
                    } label: {
                        Label("Change Color", systemImage: "paintpalette.fill")
                    }
                    
                    if isEffectivelyPlus {
                        Button {
                            cycleSecondaryColor(for: file)
                        } label: {
                            Label("Change Second Color", systemImage: "paintpalette")
                        }
                    }
                    
                    Button {
                        cycleSymbol(for: file)
                    } label: {
                        Label("Change Symbol", systemImage: "sparkles")
                    }
                } else {
                    Button {
                        withAnimation {
                            expandedFile = (expandedFile == file) ? nil : file
                        }
                    } label: {
                        Label(
                            expandedFile == file ? "Hide Color & Symbol" : "Color & Symbol",
                            systemImage: "slider.horizontal.3"
                        )
                    }
                }
                
                Button {
                    togglePin(file)
                } label: {
                    Label(
                        isPinned(file) ? "Unpin" : "Pin",
                        systemImage: isPinned(file) ? "pin.slash.fill" : "pin.fill"
                    )
                }
                
                if !isUnshareable(file) {
                    Button {
                        shareFile = file
                    } label: {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                }
                
                
      //          Button {
       //             shareFile = file
         //       } label: {
           //         Label("Share", systemImage: "square.and.arrow.up")
             //   }
                
                
                Button {
                    moveFileTarget = file
                } label: {
                    Label("Move to Folder", systemImage: "folder")
                }
                
                if isInArchive(file) {
                    Button {
                        unarchiveFile(file)
                    } label: {
                        Label("Unarchive", systemImage: "tray.and.arrow.up.fill")
                    }
                } else {
                    Button {
                        archiveFile(file)
                    } label: {
                        Label("Archive", systemImage: "archivebox.fill")
                    }
                }
                
                Button(role: .destructive) {
                    deleteFile(file)
                } label: {
                    Label("Delete", systemImage: "trash.fill")
                }
            }
            
            if cardexpand && expandedFile == file {
                cardExpandControls(for: file)
            }
        }
    }
    
    // MARK: Folder Cards
    
    @ViewBuilder
    private func folderGridCard(_ folder: URL) -> some View {
        Button {
            vm.navigateToFolder(folder)
        } label: {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.secondary.opacity(0.25))
                    .frame(height: 60)
                    .frame(maxWidth: .infinity)
                    .modifier(IOS4LibraryArtworkStyle(isEnabled: usesClassicUI, cornerRadius: 12))
                    .overlay {
                        Image(systemName: "folder.fill")
                            .font(.title3)
                            .foregroundStyle(.primary)
                    }
                
                Text(folder.lastPathComponent)
                    .font(.subheadline)
                    .lineLimit(1)
            }
            .padding(10)
            .modifier(FolderCardBackground(useGlass: liquidGlassFolderCards, isClassic: usesClassicUI))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(IOS4LibraryCardButtonStyle(isEnabled: usesClassicUI))
        .contextMenu {
            Button {
                renameFolderTarget = folder
                renameFolderName = folder.lastPathComponent
            } label: {
                Label("Rename", systemImage: "pencil")
            }
            
            Button(role: .destructive) {
                vm.deleteFolder(folder)
            } label: {
                Label("Delete", systemImage: "trash.fill")
            }
        }
    }
    
    @ViewBuilder
    private func folderListRow(_ folder: URL) -> some View {
        Button {
            vm.navigateToFolder(folder)
        } label: {
            HStack(spacing: usesCompactLibraryListDesign ? 8 : 16) {
                RoundedRectangle(cornerRadius: rowArtworkCornerRadius)
                    .fill(Color.secondary.opacity(0.25))
                    .frame(width: rowIconSize, height: rowIconSize)
                    .modifier(IOS4LibraryArtworkStyle(isEnabled: usesCompactLibraryListDesign, cornerRadius: rowArtworkCornerRadius))
                    .overlay {
                        Image(systemName: "folder.fill")
                            .font(rowIconFont)
                            .foregroundStyle(.primary)
                    }

                Text(folder.lastPathComponent)
                    .font(rowTitleFont)
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, rowVPadding)
            .modifier(LibraryRowCardStyle(isCompact: usesCompactLibraryListDesign))
        }
        .buttonStyle(IOS4LibraryCardButtonStyle(isEnabled: usesCompactLibraryListDesign))
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                vm.deleteFolder(folder)
            } label: {
                Label("Delete", systemImage: "trash.fill")
            }
            .tint(.red)
        }
        .swipeActions(edge: .leading) {
            Button {
                renameFolderTarget = folder
                renameFolderName = folder.lastPathComponent
            } label: {
                Label("Rename", systemImage: "pencil")
            }
            .tint(.blue)
        }
    }
    
    // MARK: New Folder entry point
    
    @ViewBuilder
    private var newFolderCard: some View {
        Button {
            newFolderName = ""
            showNewFolderAlert = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "folder.badge.plus")
                    .font(.subheadline)
                
                Text("New Folder")
                    .font(.subheadline)
                    .lineLimit(1)
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .modifier(NewFolderCardBackground(useGlass: liquidGlassFolderCards, isClassic: usesClassicUI))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(IOS4LibraryCardButtonStyle(isEnabled: usesClassicUI))
    }

    struct NewFolderCardBackground: ViewModifier {
        let useGlass: Bool
        var isClassic: Bool = false
        private let shape = RoundedRectangle(cornerRadius: 12)

        @ViewBuilder
        func body(content: Content) -> some View {
            if isClassic {
                content.modifier(IOS4LibraryCardSurface(cornerRadius: 12))
            } else if useGlass {
                if #available(iOS 26, *) {
                    content.glassEffect(.regular.interactive(), in: shape)
                } else {
                    content.background(dashedBorder)
                }
            } else {
                content.background(dashedBorder)
            }
        }

        private var dashedBorder: some View {
            shape
                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5]))
                .foregroundStyle(.secondary.opacity(0.5))
        }
    }
    
    @ViewBuilder
    private var newFolderRow: some View {
        Button {
            newFolderName = ""
            showNewFolderAlert = true
        } label: {
            Group {
                if usesCompactLibraryListDesign {
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: rowArtworkCornerRadius)
                            .fill(LinearGradient(colors: [.blue, .cyan], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: rowIconSize, height: rowIconSize)
                            .modifier(IOS4LibraryArtworkStyle(isEnabled: true, cornerRadius: rowArtworkCornerRadius))
                            .overlay {
                                Image(systemName: "folder.badge.plus")
                                    .font(rowIconFont)
                                    .foregroundStyle(.white)
                            }

                        Text("New Folder")
                            .font(rowTitleFont)
                            .foregroundStyle(.primary)

                        Spacer()
                    }
                } else {
                    HStack(spacing: 10) {
                        Image(systemName: "folder.badge.plus")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(width: 20)

                        Text("New Folder")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        Spacer()
                    }
                }
            }
            .padding(.vertical, usesCompactLibraryListDesign ? rowVPadding : 4)
            .modifier(LibraryRowCardStyle(isCompact: usesCompactLibraryListDesign))
        }
        .buttonStyle(IOS4LibraryCardButtonStyle(isEnabled: usesCompactLibraryListDesign))
    }
    
    func symbolKey(for file: URL) -> String {
        "quizSymbol-\(file.lastPathComponent)"
    }

    func applyOnlineQuizStyle(to file: URL, quiz: OnlineQuiz) {
        let d = UserDefaults.standard
        let offset = isEffectivelyPlus ? 1 : 0

        if let i = OnlineQuizColor.names.firstIndex(of: quiz.color.lowercased()) {
            d.set(i + offset, forKey: colorKey(for: file))
        }
        if let c2 = quiz.color2,
           let i = OnlineQuizColor.names.firstIndex(of: c2.lowercased()) {
            d.set(i + offset, forKey: secondaryColorKey(for: file))
        }

        let symbolIndex = cardSymbols.firstIndex { sym in
            switch sym {
            case .system(let n), .custom(let n): return n == quiz.symbol
            }
        } ?? 0
        d.set(symbolIndex, forKey: symbolKey(for: file))
    }
    
    func symbolForFile(_ file: URL) -> CardSymbol {
        let key = symbolKey(for: file)
        
        if let index = UserDefaults.standard.object(forKey: key) as? Int,
           index >= 0, index < cardSymbols.count {
            return cardSymbols[index]
        }
        
        UserDefaults.standard.set(0, forKey: key)
        return cardSymbols[0]
    }
    func cycleSymbol(for file: URL) {
        let key = symbolKey(for: file)
        
        let current =
        UserDefaults.standard.object(forKey: key) as? Int ?? 0
        
        let next = (current + 1) % cardSymbols.count
        
        UserDefaults.standard.set(next, forKey: key)
        
        vm.loadFiles()
    }
    
    // MARK: Pinning
    
    func pinKey(for file: URL) -> String {
        "quizPinned-\(file.lastPathComponent)"
    }
    
    func isPinned(_ file: URL) -> Bool {
        UserDefaults.standard.bool(forKey: pinKey(for: file))
    }
    
    func togglePin(_ file: URL) {
        UserDefaults.standard.set(!isPinned(file), forKey: pinKey(for: file))
        vm.loadFiles()
    }
    
    private var pinnedFiles: [URL] {
        vm.allLibraryFiles().filter { isPinned($0) }
    }
    
    // MARK: Archive
    
    func isInArchive(_ file: URL) -> Bool {
        file.deletingLastPathComponent().standardizedFileURL.path
        == ArchiveStore.folderURL.standardizedFileURL.path
    }
    
    func archiveFile(_ file: URL) {
        vm.moveFile(file, toFolder: ArchiveStore.folderURL)
    }
    
    func unarchiveFile(_ file: URL) {
        vm.moveFile(file, toFolder: ShoquizViewModel.docs)
    }
    
    // MARK: Card Expand (horizontal color / symbol sliders)
    
    func selectedColorIndex(for file: URL) -> Int {
        UserDefaults.standard.object(forKey: colorKey(for: file)) as? Int ?? -1
    }
    func selectedsecondColorIndex(for file: URL) -> Int {
        UserDefaults.standard.object(forKey: secondaryColorKey(for: file)) as? Int ?? -1
    }
    
    func setColorIndex(_ index: Int, for file: URL) {
        UserDefaults.standard.set(index, forKey: colorKey(for: file))
        vm.loadFiles()
    }
    func setSecondaryColorIndex(_ index: Int, for file: URL) {
        UserDefaults.standard.set(index, forKey: secondaryColorKey(for: file))
        vm.loadFiles()
    }
    
    func selectedSymbolIndex(for file: URL) -> Int {
        UserDefaults.standard.object(forKey: symbolKey(for: file)) as? Int ?? 0
    }
    
    func setSymbolIndex(_ index: Int, for file: URL) {
        UserDefaults.standard.set(index, forKey: symbolKey(for: file))
        vm.loadFiles()
    }
    
    func isTagSelected(_ tag: QuizTag, for file: URL) -> Bool {
        QuizTagStore.tags(for: file).contains(where: { $0.id == tag.id })
    }

    func toggleTag(_ tag: QuizTag, for file: URL) {
        var tags = QuizTagStore.tags(for: file)
        if let index = tags.firstIndex(where: { $0.id == tag.id }) {
            tags.remove(at: index)
        } else {
            tags.append(tag)
        }
        QuizTagStore.setTags(tags, for: file)
        vm.loadFiles()
    }
    
    @ViewBuilder
      private func cardExpandControls(for file: URL) -> some View {
          VStack(alignment: .leading, spacing: 8) {
              Text("Color")
                  .font(.caption2)
                  .foregroundStyle(.secondary)
              
              ScrollView(.horizontal, showsIndicators: false) {
                  HStack(spacing: 10) {
                      ForEach(Array(cardColors.enumerated()), id: \.offset) { index, color in
                          Circle()
                              .fill(color)
                              .frame(width: 28, height: 28)
                              .overlay {
                                  if selectedColorIndex(for: file) == index {
                                      Circle().stroke(Color.primary, lineWidth: 2)
                                  }
                              }
                              .onTapGesture {
                                  setColorIndex(index, for: file)
                              }
                      }
                  }
                  .padding(.horizontal, 2)
              }
              if isEffectivelyPlus {
                  Text("Secondary Color")
                      .font(.caption2)
                      .foregroundStyle(.secondary)
                  
                  ScrollView(.horizontal, showsIndicators: false) {
                      HStack(spacing: 10) {
                          ForEach(Array(cardColors.enumerated()), id: \.offset) { index, color in
                              Circle()
                                  .fill(color)
                                  .frame(width: 28, height: 28)
                                  .overlay {
                                      if selectedsecondColorIndex(for: file) == index {
                                          Circle().stroke(Color.primary, lineWidth: 2)
                                      }
                                  }
                                  .onTapGesture {
                                      setSecondaryColorIndex(index, for: file)
                                  }
                          }
                      }
                      .padding(.horizontal, 2)
                  }
              }
              
              Text("Symbol")
                  .font(.caption2)
                  .foregroundStyle(.secondary)
              
              ScrollView(.horizontal, showsIndicators: false) {
                  HStack(spacing: 10) {
                      ForEach(Array(cardSymbols.enumerated()), id: \.offset) { index, symbol in
                          symbol.image
                              .font(.title3)
                              .frame(width: 32, height: 32)
                              .background(
                                  Circle().fill(
                                      selectedSymbolIndex(for: file) == index
                                      ? Color.accentColor.opacity(0.25)
                                      : Color.secondary.opacity(0.12)
                                  )
                              )
                              .onTapGesture {
                                  setSymbolIndex(index, for: file)
                              }
                      }
                  }
                  .padding(.horizontal, 2)
              }

              HStack {
                  Text("Tags")
                      .font(.caption2)
                      .foregroundStyle(.secondary)

                  Spacer()

                  Button {
                      tagPickerFile = file
                  } label: {
                      Text("Edit Tags")
                          .font(.caption2)
                  }
                  .buttonStyle(.borderless)
              }

              let allTags = QuizTagStore.allTags()
              
              if allTags.isEmpty {
                  Text("No tags yet. Add one from a file's \"Edit Tags\" menu.")
                      .font(.caption2)
                      .foregroundStyle(.secondary)
              } else {
                  ScrollView(.horizontal, showsIndicators: false) {
                      HStack(spacing: 8) {
                          ForEach(allTags) { tag in
                              TagChipView(tag: tag, isSelected: isTagSelected(tag, for: file))
                                  .onTapGesture {
                                      toggleTag(tag, for: file)
                                  }
                          }
                      }
                      .padding(.horizontal, 2)
                  }
              }
          }
          .padding(.top, 6)
          .padding(.horizontal, 4)
          .transition(.opacity.combined(with: .move(edge: .top)))
      }
    
    func deleteFile(_ file: URL) {
        do {
            RecentlyDeletedStore.moveToTrash(file)
            
            UserDefaults.standard.removeObject(
                forKey: colorKey(for: file)
            )
            UserDefaults.standard.removeObject(
                forKey: secondaryColorKey(for: file)
            )
            UserDefaults.standard.removeObject(
                forKey: symbolKey(for: file)
            )
            UserDefaults.standard.removeObject(
                forKey: pinKey(for: file)
            )
            QuizTagStore.removeAllTags(for: file)
            
            if vm.selectedFile == file {
                vm.selectedFile = nil
                vm.data = nil
                vm.questions = []
                vm.results = []
            }
            
            vm.loadFiles()
            
        }
    }
    
    private func handleLibraryScroll(offset: CGFloat) {
        guard !nonscroll else {
            if tagFilterBarCollapsed {
                withAnimation(.easeInOut(duration: 0.25)) {
                    tagFilterBarCollapsed = false
                }
            }
            lastLibraryScrollOffset = offset
            return
        }

        let delta = offset - lastLibraryScrollOffset

        if delta < -8 && !tagFilterBarCollapsed {
            withAnimation(.easeInOut(duration: 0.25)) {
                tagFilterBarCollapsed = true
            }
        } else if delta > 8 && tagFilterBarCollapsed {
            withAnimation(.easeInOut(duration: 0.25)) {
                tagFilterBarCollapsed = false
            }
        }

        lastLibraryScrollOffset = offset
    }
    
    // shoquiz view model
    
    @StateObject private var vm = ShoquizViewModel()
    @State private var tab: Int = 0
    @State private var shouldHideSearchTab: Bool = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var teachMeAvailable = ContentView.currentTeachMeAvailability()

    private static func currentTeachMeAvailability() -> Bool {
        if #available(iOS 16.0, *) { return ShoquizAI.isAvailable }
        return false
    }
    @State private var showImporter = false
    @AppStorage("useListLayout") private var useListLayout: Bool = false
    @AppStorage("debugMeEverything")
    private var debugMeEverything: Bool = false
    @AppStorage("ankimode")
    private var ankimode: Bool = false
    @AppStorage("trophieson")
    private var trophieson: Bool = false
    @AppStorage("moomy")
    private var moomy: Bool = false
    var initialFileURL: URL? = nil
    
    
    init(standaloneFile: URL? = nil) {
        self.standaloneFile = standaloneFile
        UNUserNotificationCenter.current().delegate = ShoquizNotificationDelegate.shared
        AppBootstrap.once()
    }
    
    @available(iOS 26.0, *)
    private struct NonscrollTabBarModifier: ViewModifier {
        let nonscroll: Bool
        
        func body(content: Content) -> some View {
            if nonscroll {
                content
                    .tabBarMinimizeBehavior(.never)
            } else {
                content
                    .tabBarMinimizeBehavior(.onScrollDown)
            }
        }
    }
#if !targetEnvironment(macCatalyst)
    private struct HingePresenceModifier: ViewModifier {
        @Binding var shouldHideSearchTab: Bool
        @Binding var selectedTab: Int

        @ViewBuilder
        func body(content: Content) -> some View {
            if #available(iOS 27.1, *) {
                content.onHingeChange(isEnabled: true) { _, newContext in
                    let newShouldHideSearchTab = newContext.hinge.map { $0.status != .closed } ?? false
                    if shouldHideSearchTab != newShouldHideSearchTab {
                        shouldHideSearchTab = newShouldHideSearchTab
                        if newShouldHideSearchTab && selectedTab == 7 {
                            selectedTab = 0
                        }
                    }
                }
            } else {
                content
            }
        }
    }
    #endif
    
    private var libraryTabTitle: String {
  //      libraryMode == .projects ? "Projects" : "Library"
        libraryMode == .projects ? "Library" : "Library"
    }

    private var libraryTabSymbol: String {
    //    libraryMode == .projects ? "square.stack.3d.up" : "folder"
        libraryMode == .projects ? "folder" : "folder"
    }

    private var shouldShowSearchTab: Bool {
        !usesClassicUI
            && libraryMode != .teacher
            && libraryMode != .normal
            && !shouldHideSearchTab
    }

    private var classicTabItems: [ClassicTabItem] {
        var items = [
            ClassicTabItem(id: 0, title: "Library", systemImage: libraryTabSymbol)
        ]
        if teachMeAvailable {
            items.append(ClassicTabItem(id: 14, title: "Teach Me", systemImage: "sparkles"))
        }
        if !ankimode && trophieson && !teacherMode {
            items.append(ClassicTabItem(id: 6, title: "Trophies", systemImage: "trophy"))
        }

        items.append(ClassicTabItem(id: 5, title: "Planner", systemImage: "calendar"))

        if #available(iOS 26.0, *), piracy {
            items.append(ClassicTabItem(id: 10, title: "simple finder", systemImage: "magnifyingglass"))
            items.append(ClassicTabItem(id: 11, title: "simpler finder", systemImage: "text.magnifyingglass"))
        }

        if libraryMode == .teacher {
            items.append(ClassicTabItem(id: 9, title: "Converter", systemImage: "arrow.left.arrow.right"))
            items.append(ClassicTabItem(id: 12, title: "Export", systemImage: "play.laptopcomputer"))
        }

        if debugMeEverything {
            items.append(ClassicTabItem(id: 8, title: "dme", systemImage: "wrench.and.screwdriver.fill"))
        }

        if libraryMode == .normal {
            items.append(ClassicTabItem(id: 13, title: "Analytics", systemImage: "chart.xyaxis.line"))
        }

        items.append(ClassicTabItem(id: 4, title: "Quiz Maker", systemImage: "hammer.fill"))

        if #available(iOS 26.0, *), shouldShowSearchTab {
            items.append(ClassicTabItem(id: 7, title: "Search", systemImage: "magnifyingglass"))
        }

        return items
    }

    private var classicSimpleTabItems: [ClassicTabItem] {
        var items = [
            ClassicTabItem(id: 0, title: "Tests", systemImage: "book.fill"),
            ClassicTabItem(id: 6, title: "Stars", systemImage: "star.fill")
        ]
        if #available(iOS 26.0, *) {
            items.append(ClassicTabItem(id: 15, title: "Scan", systemImage: "camera.viewfinder"))
        }
        return items
    }
    
    var body: some View {
        
        
        Group {
            if let file = standaloneFile {
                standaloneQuizView(file)
            } else if libraryMode == .simple {
                simpleModeRootView
            } else if #available(iOS 26.0, *) {
                
                TabView(selection: $tab) {
                    
                    Tab(libraryTabTitle, systemImage: libraryTabSymbol, value: 0) {
                        library.modifier(ClassicTabBarContentModifier(isEnabled: usesClassicUI))
                    }
                    
                    if !ankimode {
                        
                        if trophieson && !teacherMode {
                            Tab("Trophies", systemImage: "trophy", value: 6) {
                                trophie.modifier(ClassicTabBarContentModifier(isEnabled: usesClassicUI))
                            }
                        }
                    }
                    if teachMeAvailable && isEffectivelyPlus {
                        Tab("Teach Me", systemImage: "sparkles", value: 14) {
                            teacher.modifier(ClassicTabBarContentModifier(isEnabled: usesClassicUI))
                        }
                    }
                    
                    Tab("Planner", systemImage: "calendar", value: 5) {
                        planner.modifier(ClassicTabBarContentModifier(isEnabled: usesClassicUI))
                    }
                    if piracy {
                        Tab("simple finder", systemImage: "finder", value: 10) {
                            simplefinderview().modifier(ClassicTabBarContentModifier(isEnabled: usesClassicUI))
                        }
                        Tab("simpler finder", systemImage: "finder", value: 11) {
                            simplefinderview().modifier(ClassicTabBarContentModifier(isEnabled: usesClassicUI))
                        }
                    }
                    
                    if   libraryMode == .teacher {
                    Tab("Converter", systemImage: "doc.on.doc.fill", value: 9) {
                    converter.modifier(ClassicTabBarContentModifier(isEnabled: usesClassicUI))
                        }
                        Tab("ChromeBook Export", systemImage: "play.laptopcomputer", value: 12) {
                        web.modifier(ClassicTabBarContentModifier(isEnabled: usesClassicUI))
                            }
                    }
                    if debugMeEverything {
                        Tab("dme", systemImage: "battery.100percent.bolt", value: 8) {
                            debug.modifier(ClassicTabBarContentModifier(isEnabled: usesClassicUI))
                        }
                    }
                    if libraryMode == .normal {
                        Tab("Analytics", systemImage: "chart.xyaxis.line", value: 13) {
                            ana.modifier(ClassicTabBarContentModifier(isEnabled: usesClassicUI))
                        }
                    }
                        Tab("Quiz Maker", systemImage: "hammer.fill", value: 4) {
                            cardmakerdeb.modifier(ClassicTabBarContentModifier(isEnabled: usesClassicUI))
                        }

                    
                    if shouldShowSearchTab {
                        Tab(
                            "Search",
                            systemImage: "magnifyingglass",
                            value: 7,
                            role: .search
                        ) {
                            search.modifier(ClassicTabBarContentModifier(isEnabled: usesClassicUI))
                        }
                    }
                }
                .modifier(TabViewSearchableModifier(
                    text: $librarySearchText,
                    isEnabled: !usesClassicUI
                ))
                .modifier(
                    
                    NonscrollTabBarModifier(nonscroll: nonscroll)
                    
                )
                .tabViewSearchActivation(.searchTabSelection)
                .modifier(ClassicTabBarHostModifier(
                    isEnabled: usesClassicUI,
                    items: classicTabItems,
                    selection: $tab
                ))
                
            } else if #available(iOS 16.0, *) {
                
                // MARK: iOS 16–18: Study/Quiz reached via Library's
                // confirmation dialog + .fullScreenCover(item:).
                
                TabView(selection: $tab) {
                    
                    library
                        .modifier(ClassicTabBarContentModifier(isEnabled: usesClassicUI))
                        .tabItem {
                            Label(libraryTabTitle, systemImage: libraryTabSymbol)
                        }
                        .tag(0)
                    
                    if !ankimode {
                        
                        if trophieson && !teacherMode {
                            trophie
                                .modifier(ClassicTabBarContentModifier(isEnabled: usesClassicUI))
                                .tabItem {
                                    if #available(iOS 17.0, *) {
                                        Label("Trophies", systemImage: "trophy")
                                    } else {
                                        Label("Trophies", image: "trophy")
                                    }
                                }
                                .tag(6)
                        }
                    }
                    
                    planner
                        .modifier(ClassicTabBarContentModifier(isEnabled: usesClassicUI))
                        .tabItem {
                            Label("Planner", systemImage: "calendar")
                        }
                        .tag(5)
                    
                    if libraryMode == .teacher {
                        converter
                            .modifier(ClassicTabBarContentModifier(isEnabled: usesClassicUI))
                            .tabItem {
                                Label("Converter", systemImage: "doc.on.doc.fill")
                            }
                            .tag(9)

                        web
                            .modifier(ClassicTabBarContentModifier(isEnabled: usesClassicUI))
                            .tabItem {
                                Label("ChromeBook Export", systemImage: "play.laptopcomputer")
                            }
                            .tag(12)
                    }
                    
                    if debugMeEverything {
                        debug
                            .modifier(ClassicTabBarContentModifier(isEnabled: usesClassicUI))
                            .tabItem {
                                if #available(iOS 17.0, *) {
                                    Label("dme", systemImage: "battery.100percent.bolt")
                                } else {
                                    Label("dme", image: "battery.100percent.bolt")
                                }
                            }
                            .tag(8)
                    }
                    if libraryMode == .normal {
                        ana
                            .modifier(ClassicTabBarContentModifier(isEnabled: usesClassicUI))
                            .tabItem {
                                Label("Analytics", systemImage: "chart.xyaxis.line")
                            }
                            .tag(13)
                    }
                    
                    if debugFakeMembership {
                        cardmakerdeb
                            .modifier(ClassicTabBarContentModifier(isEnabled: usesClassicUI))
                            .tabItem {
                                Label("Quiz Maker", systemImage: "hammer.fill")
                            }
                            .tag(4)
                    } else {
                        cardmakerdeb
                            .modifier(ClassicTabBarContentModifier(isEnabled: usesClassicUI))
                            .tabItem {
                                Label("Quiz Maker", systemImage: "hammer.fill")
                            }
                            .tag(4)
                    }
                }
                .modifier(ClassicTabBarHostModifier(
                    isEnabled: usesClassicUI,
                    items: classicTabItems,
                    selection: $tab
                ))
                
            } else {
                
                // MARK: iOS 15: no .fullScreenCover(item:) at all.
                // Study and Quiz are real tabs instead of a popup.
                
                TabView(selection: $tab) {
                    
                    libraryIOS15
                        .tabItem {
                            Label(libraryTabTitle, systemImage: libraryTabSymbol)
                        }
                        .tag(0)
                    
                    if showIOS15StudyTab {
                        studyTab
                            .tabItem {
                                Label("Study", systemImage: "book")
                            }
                            .tag(1)
                    }
                    
                    if !ankimode {
                        
                        if showIOS15QuizTab {
                            quizTab
                                .tabItem {
                                    Label("Quiz", systemImage: "graduationcap")
                                }
                                .tag(2)
                        }
                        
                        if trophieson {
                            trophie
                                .tabItem {
                                    Label("Trophies", image: "trophy")
                                }
                                .tag(6)
                        }
                    }
                    
                    planner
                        .tabItem {
                            Label("Planner", systemImage: "calendar")
                        }
                        .tag(5)
                    
                    
                  
                        cardmakerdeb
                            .tabItem {
                                Label("Quiz Maker", systemImage: "hammer.fill")
                            }
                            .tag(4)

                }
                .modifier(ClassicTabBarModifier(isEnabled: usesClassicUI))
            }
        }
#if !targetEnvironment(macCatalyst)
        .modifier(HingePresenceModifier(
            shouldHideSearchTab: $shouldHideSearchTab,
            selectedTab: $tab
        ))
        #endif
        .overlay(alignment: .top) {
            if libraryMode != .simple {
                ActivityPill()
            }
        }
        .onAppear {
            QuickActionManager.shared.firePendingActionIfNeeded()
        }

        .modifier(QuizShareModifier(vm: vm, sendFile: $sendShareFile))
        .onChange(of: librarySearchText) { newValue in
            if newValue.lowercased() == "qzjvpk" {
                debugMeEverything = true
                librarySearchText = ""
            }
        }
        .onChange(of: librarySearchText) { newValue in
            if newValue.lowercased() == "qzjve" {
                debugFakeMembership = true
                librarySearchText = ""
            }
        }
        .onChange(of: librarySearchText) { newValue in
            if newValue.lowercased() == "qzjvno" {
                debugFakeMembership = false
                librarySearchText = ""
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                teachMeAvailable = Self.currentTeachMeAvailability()
            }
        }
        .onChange(of: teachMeAvailable) { available in
            if !available && tab == 14 {
                tab = 0
            }
        }
            .onChange(of: tab) { newTab in
                let names = [0: "library", 1: "study", 2: "quiz", 4: "maker", 5: "planner",
                             6: "trophies", 7: "search", 8: "debug", 9: "converter",
                             12: "web_builder", 14: "teach_me"]
                Analytics.shared.track("tab_view", ["tab": names[newTab] ?? "\(newTab)"])
            }
            .onChange(of: libraryModeRaw) { newMode in
                Analytics.shared.track("mode_change", ["mode": newMode])
            }
            .onChange(of: usesClassicUI) { isClassic in
                if isClassic {
                    librarySearchText = ""
                    if tab == 7 {
                        tab = 0
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .shoquizOpenFile)) { note in
                guard let fileName = note.userInfo?["fileName"] as? String else { return }

                if let match = vm.files.first(where: { $0.lastPathComponent == fileName }) {
                    openInQuiz(match)
                    // Spaced repetition: only quiz the cards that are due
                    if let keys = note.userInfo?["dueKeys"] as? [String] {
                        let wanted = Set(keys)
                        vm.questions = vm.questions.filter { wanted.contains($0.0) }
                    }
                }
            }
        .onReceive(NotificationCenter.default.publisher(for: .shoquizOpenFile)) { note in
            guard let fileName = note.userInfo?["fileName"] as? String else { return }
            
            if let match = vm.files.first(where: { $0.lastPathComponent == fileName }) {
                openInQuiz(match)
            }
        }
        
        .onFourFingerLongPress {
            showDebugEverything = true
        }
#if canImport(FLEX)
            .onFiveFingerLongPress {
                FLEXManager.shared.showExplorer()
            }
#endif
        .fullScreenCover(isPresented: $showDebugEverything) {
            if #available(iOS 16.0, *) {
                NavigationStack {
                    DebugMeEverythingView()
                        .toolbar {
                            ToolbarItem(placement: .navigationBarTrailing) {
                                Button("Done") {
                                    showDebugEverything = false
                                }
                            }
                        }
                }
            } else {
                NavigationView {
                    DebugMeEverythingView()
                        .toolbar {
                            ToolbarItem(placement: .navigationBarTrailing) {
                                Button("Done") {
                                    showDebugEverything = false
                                }
                            }
                        }
                }
                .navigationViewStyle(.stack)
            }
        }
        .fullScreenCover(isPresented: $showIOS15Onboarding) {
            if #available(iOS 16.0, *) {
                QueWelcomeOnboardingView {
                    hasShowniOS15PlusFreeAlert = true
                    showIOS15Onboarding = false
                }
                .interactiveDismissDisabled()
            } else {
                IOS15WelcomeOnboardingView {
                    hasShowniOS15PlusFreeAlert = true
                    showIOS15Onboarding = false
                }
                .interactiveDismissDisabled()
            }
        }
        .onAppear {
            QuickActionManager.shared.firePendingActionIfNeeded()

            if !hasShowniOS15PlusFreeAlert && standaloneFile == nil {
                // brand-new install: onboarding shows instead, so skip What's New for this version
                showIOS15Onboarding = true
                whatsNewLastSeen = appVersion
            } else {
                checkWelcome()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            trial.refresh()
        }
        .sheet(isPresented: $showWelcome) {
            WhatsNewView(showTrialOffer: welcomeShowsTrial) { showWelcome = false }
        }
        #if !targetEnvironment(macCatalyst)
        .modifier(ClassicUIThemeModifier(isEnabled: usesClassicUI))
        .oldOSKeyboardHost(classicKeyboard, isEnabled: usesClassicUI)
#endif
    }
    
    private func checkWelcome() {
        guard standaloneFile == nil, whatsNewLastSeen != appVersion else { return }
        whatsNewLastSeen = appVersion   // mark seen immediately so it only shows once

        // offer the trial only if never started and not already Plus (also skips iOS 15, where Plus is free)
        welcomeShowsTrial = !trial.hasStarted && !isEffectivelyPlus

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { showWelcome = true }
    }
    
    // MARK: - Simple Mode Root
    //
    // A much smaller, kid-friendly tab bar: just Play (Library) and,
    // if turned on, Stars (Trophies). Everything else (Maker, Planner,
    // Search, debug tabs) stays out of the way.

    @ViewBuilder
    private var simpleModeRootView: some View {
        if #available(iOS 16.0, *) {
            TabView(selection: $tab) {
                library
                    .modifier(ClassicTabBarContentModifier(isEnabled: usesClassicUI))
                    .tabItem {
                        Label("Tests", systemImage: "questionmark.text.page.fill")
                    }
                    .tag(0)

                     trophie
                        .modifier(ClassicTabBarContentModifier(isEnabled: usesClassicUI))
                        .tabItem {
                            Label("Stars", systemImage: "star.fill")
                        }
                    .tag(6)
#if !targetEnvironment(macCatalyst)
                if #available(iOS 16.0, *), ShoquizAI.isAvailable {
                    WorksheetScannerView(simpleMode: true)
                        .modifier(ClassicTabBarContentModifier(isEnabled: usesClassicUI))
                        .tabItem {
                            Label("Scan", systemImage: "camera.viewfinder")
                        }
                        .tag(15)
                }
                #endif
                
            }
            .modifier(ClassicTabBarHostModifier(
                isEnabled: usesClassicUI,
                items: classicSimpleTabItems,
                selection: $tab
            ))
        } else {
            libraryIOS15
        }
    }

    // CardMaker Variable
    var cardmaker: some View {
        
        Group {
            if vm.quizActive {
                
                VStack {
                    Text("Quiz in Progress")
                        .font(.title.bold())
                    
                    Text("Maker is disabled during a quiz.")
                        .foregroundStyle(.secondary)
                }
                
            } else {
                
              //  QuizCreationChooserView()
                
                QuizCreationChooserViewDeb()
                
            }
        }
    }
    
        // ana+web Variable
    var web: some View {
        
        Group {
            if vm.quizActive {
                
                VStack {
                    Text("Quiz in Progress")
                        .font(.title.bold())
                    
                    Text("ChromeBook Export is disabled during a quiz.")
                        .foregroundStyle(.secondary)
                }
                
            } else {
                
                WebBuilderView()
                
            }
        }
    }
    
    var ana: some View {
        
        Group {

                AnalyticsReportView()
        }
    }
    
    
    // search Variable
    
    var search: some View {
        
        Group {
            if vm.quizActive {
                
                VStack {
                    Text("Quiz in Progress")
                        .font(.title.bold())
                    
                    Text("Search is disabled during a quiz.")
                        .foregroundStyle(.secondary)
                }
                
            } else {
                if #available(iOS 16.0, *) {
                    NavigationStack {
                        Group {
                            if librarySearchText.isEmpty {
                                if #available(iOS 17.0, *) {
                                    ContentUnavailableView(
                                        "Search Library",
                                        systemImage: "magnifyingglass"
                                    )
                                } else {
                                    VStack(spacing: 12) {
                                        Image(systemName: "magnifyingglass")
                                            .font(.system(size: 40))
                                            .foregroundStyle(.secondary)
                                        
                                        Text("Search Library")
                                            .font(.headline)
                                    }
                                }
                            } else {
                                libraryFileList
                            }
                        }
                        .navigationTitle("Search")
                        .background {
                            if usesRegularWidthLibraryLayout && usesCompactLibraryListDesign {
                                LibraryStripesBackground()
                            }
                        }
                    }
                    
                }
            }
        }
    }
    
    
       // maker deb Variable
    var cardmakerdeb: some View {
        
        Group {
            if vm.quizActive {
                
                VStack {
                    Text("Quiz in Progress")
                        .font(.title.bold())
                    
                    Text("Maker is disabled during a quiz.")
                        .foregroundStyle(.secondary)
                }
                
            } else {
                
                QuizCreationChooserViewDeb(libraryBackgroundActive: libraryBackgroundActive)
                
            }
        }
    }
    
    
    // converter Variable
    var converter: some View {
        
        Group {
            if vm.quizActive {
                
                VStack {
                    Text("Quiz in Progress")
                        .font(.title.bold())
                    
                    Text("Converter is disabled during a quiz.")
                        .foregroundStyle(.secondary)
                }
                
            } else {
                
                ConverterView()
                
            }
        }
    }
    
    
    // debug me everything Variable
    var debug: some View {
        
        Group {
            if vm.quizActive {
                
                DebugMeEverythingView()
                
            } else {
                
                DebugMeEverythingView()
                
            }
        }
    }
    
    // planner variable
    var planner: some View {
        
        Group {
            if vm.quizActive {
                
                VStack {
                    Text("Quiz in Progress")
                        .font(.title.bold())
                    
                    Text("Planner is disabled during a quiz.")
                        .foregroundStyle(.secondary)
                }
                
            } else {
                
                PlannerView(vm: vm)
                
            }
        }
    }
    
    
    // Intelligence Variable
    
    var worksheetScanner: some View {
        
        Group {
            if vm.quizActive {
                
                VStack {
                    Text("Quiz in Progress")
                        .font(.title.bold())
                    
                    Text("Intelligence is disabled during a quiz.")
                        .foregroundStyle(.secondary)
                }
                
            } else {
                
#if !targetEnvironment(macCatalyst)
                if !relayout && AB && worksheetscanlibrary {
                    if #available(iOS 16.0, *), ShoquizAI.isAvailable {
                        NavigationLink {
                            WorksheetScannerView()
                        } label: {
                            Text("Scan Document")
                        }
                        .buttonStyle(.borderless)
                    }
                }
#endif // !targetEnvironment(macCatalyst)
                
            }
        }
    }
    
    // trophies Variable
    
    var trophie: some View {
        
        Group {
            if vm.quizActive {
                
                VStack {
                    Text("Quiz in Progress")
                        .font(.title.bold())
                    
                    Text("Trophies are disabled during a quiz.")
                        .foregroundStyle(.secondary)
                }
                
            } else {
                
                TrophiesView(trophies: vm.trophies, quizPoints: vm.quizPoints)
                
                
            }
        }
    }
    
    
    // teacher Variable
    
    var teacher: some View {
        
        Group {
            if vm.quizActive {
                
                VStack {
                    Text("Quiz in Progress")
                        .font(.title.bold())
                    
                    Text("Teach Me is disabled during a quiz.")
                        .foregroundStyle(.secondary)
                }
                
            } else {
                if #available(iOS 16.0, *) {
                            TeachMeView(
                                missed: teachMeItems(),
                                whole: teachMeWholeQuizItems(),
                                startWith: .missed,
                                quizTitle: teachMeTitle,
                                userName: myDisplayName,
                                examDate: teachMeExamDate(),
                                showsDone: false
                            )
                        }
            }
        }
    }
    
    
    
    // MARK: FILE PICKER (UNCHANGED, NOW COPIES INTO DOCS)
    
    func openQuiz(_ file: URL) {
        vm.selectedFile = file
        vm.loadFileAtURL(file)
        showIOS15QuizTab = true
        
        RecentQuizzesStore.shared.markOpened(
            title: file.deletingPathExtension().lastPathComponent,
            fileName: file.lastPathComponent
        )
    }
    
    func openInQuiz(_ file: URL) {
        Analytics.shared.track("quiz_open")
        openQuiz(file)
        if #available(iOS 16.0, *) {
            activeMode = .quiz(file)
        } else {
            tab = 2
        }
    }
    
    func openInStudy(_ file: URL) {
        Analytics.shared.track("study_open", ["flashcards": studyflashcards])
        vm.selectedFile = file
        vm.loadFileAtURL(file)
        showIOS15StudyTab = true
        if #available(iOS 16.0, *) {
            activeMode = .study(file)
        } else {
            tab = 1
        }
    }
    
  
    
    func openInAnswerKey(_ file: URL) {
        vm.selectedFile = file
        vm.loadFileAtURL(file)
        if #available(iOS 16.0, *) {
            activeMode = .answerKey(file)
        }
    }
    
    func openInVoice(_ file: URL) {
        openQuiz(file)
        if #available(iOS 16.0, *) {
            activeMode = .voice(file)
        }
        // Voice is only ever offered from iOS 26+ call sites, so there's
        // no iOS 15 fallback needed here.
    }
    
    func loadQuizFile(_ url: URL) {
        vm.loadFileAtURL(url)
    }
    
    // MARK: Library
    
    
    @ViewBuilder
    private func standaloneQuizView(_ file: URL) -> some View {
        if #available(iOS 16.0, *) {
            NavigationStack { standaloneQuizBody(file) }
        } else {
            NavigationView { standaloneQuizBody(file) }
                .navigationViewStyle(.stack)
        }
    }

    private func standaloneQuizBody(_ file: URL) -> some View {
        Group {
            if standaloneMode == 0 {
                quiz
            } else {
                studyContent
            }
        }
        .frame(maxWidth: 720)
        .frame(maxWidth: .infinity)
        .navigationTitle(displayName(for: file))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Mode", selection: $standaloneMode) {
                    Text("Quiz").tag(0)
                    Text("Study").tag(1)
                }
                .pickerStyle(.segmented)
                .frame(width: 180)
                .disabled(vm.quizActive)
            }
            if teacherMode {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        teacherShowAnswers.toggle()
                    } label: {
                        Image(systemName: teacherShowAnswers ? "eye.fill" : "eye.slash.fill")
                    }
                }
            }
        }
        .onAppear {
            MacWindowSizingBridge.apply()
            if vm.selectedFile != file { openQuiz(file) }
        }
    }
    
    private var filteredLibraryFiles: [URL] {
        var result = vm.files

        if !cleanMode, let tag = selectedTagFilter {
            result = QuizTagStore.files(taggedWith: tag, from: result)
        }

        guard !librarySearchText.isEmpty else {
            return result
        }

        return result.filter { file in
            file.deletingPathExtension()
                .lastPathComponent
                .localizedCaseInsensitiveContains(librarySearchText)
        }
    }
    
    @ViewBuilder
    private func fileListRow(_ file: URL) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                menuFile = file
            } label: {
                
                if useListLayout && circlelist && !usesCompactLibraryListDesign {
                    
                    HStack {
                        
                        Circle()
                            .fill(cardFill(for: file))
                            .frame(width: 22, height: 22)
                            .overlay {
                                symbolForFile(file).image
                                    .font(.system(size: 10))
                                    .foregroundStyle(.white)
                            }
                        
                        if isPinned(file) {
                            Image(systemName: "pin.fill")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        
                        Text(
                            file
                                .deletingPathExtension()
                                .lastPathComponent
                        )
                        .font(.body)
                        
                        Spacer()
                        
                        Text(
                            file
                                .pathExtension
                                .uppercased()
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                    .modifier(LibraryRowCardStyle(isCompact: usesCompactLibraryListDesign))
                    
                } else {
                    
                    HStack(spacing: usesCompactLibraryListDesign ? 8 : 16) {
                        if #available(iOS 26.0, *) {
                            RoundedRectangle(cornerRadius: rowArtworkCornerRadius)
                                .fill(cardFill(for: file))
                                .frame(width: rowIconSize, height: rowIconSize)
                                .modifier(IOS4LibraryArtworkStyle(isEnabled: usesCompactLibraryListDesign, cornerRadius: rowArtworkCornerRadius))
                                .overlay {
                                    symbolForFile(file).image
                                        .font(rowIconFont)
                                        .foregroundStyle(.white)
                                }
                        } else {
                            RoundedRectangle(cornerRadius: rowArtworkCornerRadius)
                                .fill(cardFill(for: file))
                                .frame(width: rowIconSize, height: rowIconSize)
                                .modifier(IOS4LibraryArtworkStyle(isEnabled: usesCompactLibraryListDesign, cornerRadius: rowArtworkCornerRadius))
                                .overlay {
                                    symbolForFile(file).image
                                        .font(rowIconFont)
                                        .foregroundStyle(.white)
                                }
                        }
                        
                        VStack(alignment: .leading, spacing: 4) {
                            
                            HStack(spacing: 4) {
                                if isPinned(file) {
                                    Image(systemName: "pin.fill")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                
                                Text(
                                    file
                                        .deletingPathExtension()
                                        .lastPathComponent
                                )
                                .font(rowTitleFont)
                            }
                            
                            if !usesCompactLibraryListDesign {
                                Text(
                                    file
                                        .pathExtension
                                        .uppercased()
                                )
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }

                            if !cleanMode && !usesCompactLibraryListDesign {
                                TagChipsRow(tags: QuizTagStore.tags(for: file))
                            }
                        }
                        
                        Spacer()
                        
                        if cardexpand && !cardexpandre {
                            Button {
                                withAnimation {
                                    expandedFile = (expandedFile == file) ? nil : file
                                }
                            } label: {
                                Image(systemName: expandedFile == file ? "chevron.up" : "slider.horizontal.3")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        if cardexpandre && cardexpand {
                            Button {
                                withAnimation {
                                    expandedFile = (expandedFile == file) ? nil : file
                                }
                            } label: {
                                Image(systemName: expandedFile == file ? "chevron.up" : "chevron.right")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        if !cardexpandre {
                            Image(systemName: "chevron.right")
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .padding(.vertical, rowVPadding)
                    .modifier(LibraryRowCardStyle(isCompact: usesCompactLibraryListDesign))
                }
            }
            .buttonStyle(IOS4LibraryCardButtonStyle(isEnabled: usesCompactLibraryListDesign))
            .contextMenu {
                if !cardexpand {
                    Button {
                        cycleColor(for: file)
                    } label: {
                        Label("Change Color", systemImage: "paintpalette.fill")
                    }
                    
                    if isEffectivelyPlus {
                        Button {
                            cycleSecondaryColor(for: file)
                        } label: {
                            Label("Change Second Color", systemImage: "paintpalette")
                        }
                    }
                    
                    Button {
                        cycleSymbol(for: file)
                    } label: {
                        Label("Change Symbol", systemImage: "sparkles")
                    }
                } else {
                    Button {
                        withAnimation {
                            expandedFile = (expandedFile == file) ? nil : file
                        }
                    } label: {
                        Label(
                            expandedFile == file ? "Hide Color & Symbol" : "Color & Symbol",
                            systemImage: "slider.horizontal.3"
                        )
                    }
                }
                
                Button {
                    togglePin(file)
                } label: {
                    Label(
                        isPinned(file) ? "Unpin" : "Pin",
                        systemImage: isPinned(file) ? "pin.slash.fill" : "pin.fill"
                    )
                }
                
                if isInArchive(file) {
                    Button {
                        unarchiveFile(file)
                    } label: {
                        Label("Unarchive", systemImage: "tray.and.arrow.up.fill")
                    }
                } else {
                    Button {
                        archiveFile(file)
                    } label: {
                        Label("Archive", systemImage: "archivebox.fill")
                    }
                }
            }
            
            .swipeActions(edge: .leading) {
                
                if !useListLayout && !isUnshareable(file) && piracy {
                    
                    Button {
                        shareFile = file
                    } label: {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    .tint(.blue)
                }
                
                if !useListLayout && piracy {
                    
                    Button {
                        shareFile = file
                    } label: {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    .tint(.blue)
                }
                
                if !cardexpand {
                    Button {
                        cycleColor(for: file)
                    } label: {
                        Label("Change Color", systemImage: "paintpalette.fill")
                    }
                    .tint(colorForFile(file))
                    
                    if isEffectivelyPlus {
                        Button {
                            cycleSecondaryColor(for: file)
                        } label: {
                            Label("Change Second Color", systemImage: "paintpalette")
                        }
                        .tint(secondaryColorForFile(file))
                    }
                    
                    Button {
                        cycleSymbol(for: file)
                    } label: {
                        Label("Change Symbol", systemImage: "sparkles")
                    }
                    .tint(.purple)
                }
                
                Button {
                    togglePin(file)
                } label: {
                    Label(
                        isPinned(file) ? "Unpin" : "Pin",
                        systemImage: isPinned(file) ? "pin.slash.fill" : "pin.fill"
                    )
                }
                .tint(.orange)
                if cardexpand {
                    Button {
                        moveFileTarget = file
                    } label: {
                        Label("Move to Folder", systemImage: "folder")
                    }
                    .tint(.blue)
                    
                    if isInArchive(file) {
                        Button {
                            unarchiveFile(file)
                        } label: {
                            Label("Unarchive", systemImage: "tray.and.arrow.up.fill")
                        }
                        .tint(.green)
                    } else {
                        Button {
                            archiveFile(file)
                        } label: {
                            Label("Archive", systemImage: "archivebox.fill")
                        }
                        .tint(.gray)
                    }
                }
            }
            
            
            
            .swipeActions(edge: .trailing) {
                
                Button(role: .destructive) {
                    deleteFile(file)
                } label: {
                    Label("Delete", systemImage: "trash.fill")
                }
                .tint(.red)
                if !cardexpand {
                    Button {
                        moveFileTarget = file
                    } label: {
                        Label("Move to Folder", systemImage: "folder")
                    }
                    .tint(.blue)
                    
                    if isInArchive(file) {
                        Button {
                            unarchiveFile(file)
                        } label: {
                            Label("Unarchive", systemImage: "tray.and.arrow.up.fill")
                        }
                        .tint(.green)
                    } else {
                        Button {
                            archiveFile(file)
                        } label: {
                            Label("Archive", systemImage: "archivebox.fill")
                        }
                        .tint(.gray)
                    }
                }
            }
            
            if cardexpand && expandedFile == file {
                cardExpandControls(for: file)
                    .padding(.leading, useListLayout ? 0 : 76)
                    .padding(.bottom, 8)
            }
        }
    }
    
    @ViewBuilder
    private var libraryFileList: some View {
        List {
            if librarySearchText.isEmpty {
                let quickAccessCount = quickAccessLibraryRowCount
                Section {
                    styledLibraryListRow(
                        wlpLibraryRow,
                        edge: librarySettingsSectionEdge(at: 0, count: quickAccessCount)
                    )
                    
                    if #available(iOS 16.0, *), ShoquizAI.isAvailable, !cleanMode {
                        styledLibraryListRow(
                            subjectQuizLibraryRow,
                            edge: librarySettingsSectionEdge(at: 1, count: quickAccessCount)
                        )
                    }
                    
                    if vm.currentFolder != ArchiveStore.folderURL {
                        styledLibraryListRow(
                            archiveLibraryRow,
                            edge: librarySettingsSectionEdge(at: quickAccessCount - 1, count: quickAccessCount)
                        )
                    }
                }
                
                if !pinnedFiles.isEmpty {
                    Section {
                        ForEach(pinnedFiles, id: \.self) { file in
                            let index = pinnedFiles.firstIndex(of: file) ?? 0
                            styledLibraryListRow(
                                fileListRow(file),
                                edge: librarySettingsSectionEdge(at: index, count: pinnedFiles.count)
                            )
                        }
                    } header: {
                        libraryListSectionHeader("Pinned")
                    }
                }
                if libraryMode == .projects {
                    Section {
                        styledLibraryListRow(
                            newProjectRow,
                            edge: librarySettingsSectionEdge(at: 0, count: allProjects.count + 1)
                        )

                        ForEach(allProjects, id: \.self) { folder in
                            let index = (allProjects.firstIndex(of: folder) ?? 0) + 1
                            styledLibraryListRow(
                                projectListRow(folder),
                                edge: librarySettingsSectionEdge(at: index, count: allProjects.count + 1)
                            )
                        }
                    } header: {
                        libraryListSectionHeader("Projects")
                    }
                }
                if !cleanMode || !vm.folders.isEmpty {
                    Section {
                        styledLibraryListRow(
                            newFolderRow,
                            edge: librarySettingsSectionEdge(at: 0, count: vm.folders.count + 1)
                        )
                        
                        ForEach(vm.folders, id: \.self) { folder in
                            let index = (vm.folders.firstIndex(of: folder) ?? 0) + 1
                            styledLibraryListRow(
                                folderListRow(folder),
                                edge: librarySettingsSectionEdge(at: index, count: vm.folders.count + 1)
                            )
                        }
                    } header: {
                        libraryListSectionHeader("Folders")
                    }
                }
            }
            
            ForEach(filteredLibraryFiles, id: \.self) { file in
                let index = filteredLibraryFiles.firstIndex(of: file) ?? 0
                styledLibraryListRow(
                    fileListRow(file),
                    edge: librarySettingsSectionEdge(at: index, count: filteredLibraryFiles.count)
                )
            }
        }
        .modifier(HideListBackgroundModifier(
            hide: libraryBackgroundActive || usesCompactLibraryListDesign
        ))
        .modifier(LibraryListPresentationStyle(
            isCompact: usesCompactLibraryListDesign,
            usesRegularWidthLayout: usesRegularWidthLibraryLayout
        ))
    }
    
    
    // MARK: - Simple Mode Library
    //
    // Not just smaller text — a completely different, much plainer
    // layout: big colorful buttons that go straight into a quiz, no
    // context menus, no tag filters, no folders.

    @ViewBuilder
    private var simpleLibraryContent: some View {
        if vm.files.isEmpty {
            VStack(spacing: 16) {
                Image(systemName: "face.smiling")
                    .font(.system(size: 60))
                    .foregroundStyle(.secondary)

                Text("No Quizzes Yet")
                    .font(.system(size: 28, weight: .heavy, design: .rounded))

                Text("Ask a grown-up to add a quiz for you!")
                    .font(.system(size: 18, design: .rounded))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding()
        } else {
            ScrollView {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 150, maximum: 190), spacing: 20)],
                    spacing: 20
                ) {
                    ForEach(filteredLibraryFiles, id: \.self) { file in
                        simpleFileButton(file)
                    }
                }
                .padding()
            }
        }
    }

    @ViewBuilder
    private func simpleFileButton(_ file: URL) -> some View {
        Button {
            openInQuiz(file)
        } label: {
            VStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 24)
                    .fill(cardFill(for: file))
                    .frame(height: 100)
                    .overlay {
                        symbolForFile(file).image
                            .font(.system(size: 40))
                            .foregroundStyle(.white)
                    }

                Text(displayName(for: file))
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .foregroundStyle(.primary)
            }
            .padding(14)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 28))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Projects
    //
    // Projects live alongside your regular quiz files — they don't
    // replace the library. A project is a board you can drop quizzes,
    // files, images, and links into.

    private var allProjects: [URL] {
        _ = projectsVersion
        return ProjectStore.allProjectFolders()
    }

    private func refreshProjects() {
        projectsVersion += 1
    }

    private func cycleProjectColor(_ folder: URL) {
        var meta = ProjectStore.meta(for: folder)
        meta.colorIndex = (meta.colorIndex + 1) % cardColors.count
        ProjectStore.save(meta, to: folder)
        refreshProjects()
    }

    private func cycleProjectSymbol(_ folder: URL) {
        var meta = ProjectStore.meta(for: folder)
        meta.symbolIndex = (meta.symbolIndex + 1) % cardSymbols.count
        ProjectStore.save(meta, to: folder)
        refreshProjects()
    }

    @ViewBuilder
    private var newProjectCard: some View {
        Button {
            newProjectName = ""
            showNewProjectAlert = true
        } label: {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5]))
                    .foregroundStyle(.secondary.opacity(0.5))
                    .frame(height: 60)
                    .overlay {
                        Image(systemName: "plus")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                    }

                Text("New Project")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(10)
            .modifier(FolderCardBackground(useGlass: liquidGlassFolderCards, isClassic: usesClassicUI))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(IOS4LibraryCardButtonStyle(isEnabled: usesClassicUI))
    }

    @ViewBuilder
    private var newProjectRow: some View {
        Button {
            newProjectName = ""
            showNewProjectAlert = true
        } label: {
            Group {
                if usesCompactLibraryListDesign {
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: rowArtworkCornerRadius)
                            .fill(LinearGradient(colors: [.blue, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: rowIconSize, height: rowIconSize)
                            .modifier(IOS4LibraryArtworkStyle(isEnabled: true, cornerRadius: rowArtworkCornerRadius))
                            .overlay {
                                Image(systemName: "plus")
                                    .font(rowIconFont)
                                    .foregroundStyle(.white)
                            }

                        Text("New Project")
                            .font(rowTitleFont)
                            .foregroundStyle(.primary)

                        Spacer()
                    }
                } else {
                    HStack(spacing: 10) {
                        Image(systemName: "plus.square.dashed")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(width: 20)

                        Text("New Project")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        Spacer()
                    }
                }
            }
            .padding(.vertical, usesCompactLibraryListDesign ? rowVPadding : 4)
            .modifier(LibraryRowCardStyle(isCompact: usesCompactLibraryListDesign))
        }
        .buttonStyle(IOS4LibraryCardButtonStyle(isEnabled: usesCompactLibraryListDesign))
    }

    @ViewBuilder
    private func projectContextMenuItems(_ folder: URL, _ meta: ProjectMeta) -> some View {
        Button {
            cycleProjectColor(folder)
        } label: {
            Label("Change Color", systemImage: "paintpalette.fill")
        }

        Button {
            cycleProjectSymbol(folder)
        } label: {
            Label("Change Symbol", systemImage: "sparkles")
        }

        Button {
            renameProjectTarget = folder
            renameProjectName = meta.name
        } label: {
            Label("Rename", systemImage: "pencil")
        }

        Button(role: .destructive) {
            ProjectStore.deleteProject(folder)
            refreshProjects()
        } label: {
            Label("Delete Project", systemImage: "trash.fill")
        }
    }

    @ViewBuilder
    private func projectCard(_ folder: URL) -> some View {
        let meta = ProjectStore.meta(for: folder)
        let itemCount = ProjectStore.items(in: folder).count

        Button {
            openProject = folder
        } label: {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(cardColors[meta.colorIndex % cardColors.count])
                    .frame(height: 60)
                    .frame(maxWidth: .infinity)
                    .modifier(IOS4LibraryArtworkStyle(isEnabled: usesClassicUI, cornerRadius: 12))
                    .overlay {
                        cardSymbols[meta.symbolIndex % cardSymbols.count].image
                            .font(.title3)
                            .foregroundStyle(.white)
                    }

                VStack(spacing: 1) {
                    Text(meta.name)
                        .font(.subheadline)
                        .lineLimit(1)

                    Text("\(itemCount) item\(itemCount == 1 ? "" : "s")")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(10)
            .modifier(FolderCardBackground(useGlass: liquidGlassFolderCards, isClassic: usesClassicUI))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(IOS4LibraryCardButtonStyle(isEnabled: usesClassicUI))
        .contextMenu {
            projectContextMenuItems(folder, meta)
        }
    }
    private var cardCornerRadius: CGFloat {
        if #available(iOS 26, *) {
            return 16
        } else {
            return 12
        }
    }
    @ViewBuilder
    private func projectListRow(_ folder: URL) -> some View {
        let meta = ProjectStore.meta(for: folder)
        let itemCount = ProjectStore.items(in: folder).count

        Button {
            openProject = folder
        } label: {
            HStack(spacing: usesCompactLibraryListDesign ? 8 : 16) {
                RoundedRectangle(cornerRadius: rowArtworkCornerRadius)
                    .fill(cardColors[meta.colorIndex % cardColors.count])
                    .frame(width: rowIconSize, height: rowIconSize)
                    .modifier(IOS4LibraryArtworkStyle(isEnabled: usesCompactLibraryListDesign, cornerRadius: rowArtworkCornerRadius))
                    .overlay {
                        cardSymbols[meta.symbolIndex % cardSymbols.count].image
                            .font(rowIconFont)
                            .foregroundStyle(.white)
                    }

                VStack(alignment: .leading, spacing: 4) {
                    Text(meta.name)
                        .font(rowTitleFont)

                    if !usesCompactLibraryListDesign {
                        Text("\(itemCount) item\(itemCount == 1 ? "" : "s")")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, rowVPadding)
            .modifier(LibraryRowCardStyle(isCompact: usesCompactLibraryListDesign))
        }
        .buttonStyle(IOS4LibraryCardButtonStyle(isEnabled: usesCompactLibraryListDesign))
        .contextMenu {
            projectContextMenuItems(folder, meta)
        }
        .swipeActions {
            Button(role: .destructive) {
                ProjectStore.deleteProject(folder)
                refreshProjects()
            } label: {
                Label("Delete", systemImage: "trash.fill")
            }
        }
    }

    @ViewBuilder
    private var libraryContent: some View {
        if libraryMode == .simple {

            simpleLibraryContent

        } else if vm.files.isEmpty && vm.folders.isEmpty && allProjects.isEmpty {
            
            Group {
                if #available(iOS 17.0, *) {
                    ContentUnavailableView {
                        Label(
                            "Library is Empty",
                            systemImage: "folder"
                        )
                    } description: {
                        Text(
                            "Open the maker tab or import an Anki deck to get started."
                        )
                    }
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "folder")
                            .font(.system(size: 40))
                            .foregroundStyle(.secondary)
                        
                        Text("Library is Empty")
                            .font(.headline)
                        
                        Text(
                            "Open the maker tab or import an Anki deck to get started."
                        )
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    }
                    .frame(
                        maxWidth: .infinity,
                        maxHeight: .infinity
                    )
                    .padding()
                }
            }
            
        } else if filteredLibraryFiles.isEmpty && !librarySearchText.isEmpty {
            
            Group {
                if #available(iOS 17.0, *) {
                    ContentUnavailableView {
                        Label(
                            "No Results",
                            systemImage: "magnifyingglass"
                        )
                    } description: {
                        Text(
                            "No quizzes match your search."
                        )
                    }
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 40))
                            .foregroundStyle(.secondary)
                        
                        Text("No Results")
                            .font(.headline)
                        
                        Text("No quizzes match your search.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(
                        maxWidth: .infinity,
                        maxHeight: .infinity
                    )
                    .padding()
                }
            }
            
        } else if horizontalSizeClass == .regular && !useListLayout {
            
            ScrollView {
                LazyVGrid(
                    columns: gridColumns,
                    spacing: 16
                ) {
                    if librarySearchText.isEmpty {
                        if libraryMode == .projects {
                            newProjectCard

                            ForEach(allProjects, id: \.self) { folder in
                                projectCard(folder)
                            }
                        }

                        wlpLibraryCard
                        
                        if #available(iOS 16.0, *), ShoquizAI.isAvailable, !cleanMode {
                            subjectQuizLibraryCard
                        }
                        
                        if vm.currentFolder != ArchiveStore.folderURL {
                            archiveLibraryCard
                        }
                        
                        newFolderCard
                        
                        ForEach(vm.folders, id: \.self) { folder in
                            folderGridCard(folder)
                        }
                        
                        if !pinnedFiles.isEmpty {
                            ForEach(pinnedFiles, id: \.self) { file in
                                fileGridCard(file)
                            }
                        }
                    }
                    
                    ForEach(
                        filteredLibraryFiles,
                        id: \.self
                    ) { file in
                        fileGridCard(file)
                    }
                }
                .padding()
            }
            
        } else {
            
            libraryFileList
        }
    }
    
    
    @ViewBuilder
    var library: some View {
        let base = Group {
            if #available(iOS 26.0, *) {
                NavigationStack {
                    libraryNavigationContent
                }
            } else {
                NavigationView {
                    libraryNavigationContent
                }
                .navigationViewStyle(.stack)
            }
        }
            .onThreeFingerLongPress {
                guard tab == 0 else { return }
                showRecentlyDeleted = true
            }
        
        
            .sheet(isPresented: $showRecentlyDeleted) {
                RecentlyDeletedView(vm: vm)
            }
            .modifier(ClassroomSheetsModifier(classroom: classroom,
                                              hostQuiz: $hostQuiz,
                                              displayName: myDisplayName))
        // .fullScreenCover(item:) crashes on iOS 15, so it is never
        // constructed there at all — not merely hidden or disabled.
        if #available(iOS 16.0, *) {
            base.fullScreenCover(item: $activeMode) { mode in
                switch mode {
                    
                case .quiz:
                    NavigationView {
                        quiz
                            .navigationTitle(
                                vm.wlpMode
                                ? "All Quizzes"
                                : (vm.selectedFile.map(displayName(for:)) ?? "Quiz")
                            )
                            .navigationBarTitleDisplayMode(.inline)
                            .toolbar {
#if !targetEnvironment(macCatalyst)

                                if !vm.quizActive {
                                    ToolbarItem(placement: .navigationBarTrailing) {
                                        Button("Done") {
                                            activeMode = nil
                                            vm.wlpMode = false
                                            vm.reset()
                                        }
                                    }
                                }

   

                                if vm.quizActive {
                                    ToolbarItem(placement: .navigationBarTrailing) {
                                        Button("Exit", role: .destructive) {
                                            showExitConfirmation = true
                                        }
                                        .confirmationDialog("Exit Quiz?", isPresented: $showExitConfirmation, titleVisibility: .visible) {
                                            Button("Exit Quiz", role: .destructive) {
                                                activeMode = nil
                                                vm.wlpMode = false
                                                vm.reset()
                                            }
                                            Button("Cancel", role: .cancel) {}
                                        } message: {
                                            Text("Are you sure you want to leave this quiz?")
                                        }
                                    }
                                }
#endif

                                if teacherMode {
                                    ToolbarItem(placement: .navigationBarLeading) {
                                        Button {
                                            teacherShowAnswers.toggle()
                                        } label: {
                                            Image(systemName: teacherShowAnswers ? "eye.fill" : "eye.slash.fill")
                                        }
                                    }
                                }
                               // if vm.quizActive && teacherMode && simpleMode {
                                 //   ToolbarItem(placement: .navigationBarTrailing) {
                                   //     Button("Exit") {
                                     //       activeMode = nil
                                       //     vm.wlpMode = false
                                         //   vm.reset()
                                       // }
                                   // }
                               // }
                            }
                    }
                    .interactiveDismissDisabled(vm.quizActive && !vm.wlpMode)
                    
                case .study:
                    NavigationView {
                        studyContent
                            .navigationTitle(
                                vm.selectedFile.map(displayName(for:))
                                ?? "Study"
                            )
                            .navigationBarTitleDisplayMode(.inline)
                            .toolbar {
                                ToolbarItem(
                                    placement: .navigationBarTrailing
                                ) {
                                    Button("Done") {
                                        activeMode = nil
                                    }
                                }
                            }
                    }
                    
                case .voice:
                    NavigationView {
                        VoiceQuizView(vm: vm) {
                            activeMode = nil
                            vm.reset()
                        }
                        .navigationTitle(
                            vm.selectedFile.map(displayName(for:))
                            ?? "Voice Quiz"
                        )
                        .navigationBarTitleDisplayMode(.inline)
                    }
                    .interactiveDismissDisabled(vm.quizActive)
                case .answerKey:
                    NavigationView {
                        TeacherAnswerKeyView(
                            title: vm.selectedFile.map(displayName(for:)) ?? "Answer Key",
                            questions: (vm.data?.questions ?? [:]).sorted { $0.key < $1.key }.map { ($0.key, $0.value) },
                            onDone: { activeMode = nil }
                        )
                    }
                case .teachMe:
                    teachMeFullScreen
                }
            }
        } else {
            base
        }
    }
    
    @ViewBuilder
    var libraryIOS15: some View {
        if vm.quizActive {
            VStack {
                Text("Quiz in Progress")
                    .font(.title.bold())
                
                Text("Library is disabled during a quiz.")
                    .foregroundStyle(.secondary)
            }
        } else {
            library
        }
    }
    
    @ViewBuilder
    private var libraryTagBar: some View {
        if libraryMode != .simple && !cleanMode {
            let tags: [QuizTag] = QuizTagStore.allTags()
            TagFilterBar(tags: tags, selected: $selectedTagFilter)
        }
    }

    private var importTypes: [UTType] {
        let exts = ["shoquizstudent", "shoquizstudentn", "shoquiz", "shobun",
                    "shoquizbundle", "shoquizn", "apkg"]
        return exts.compactMap { UTType(filenameExtension: $0) } + [.json]
    }

    private var libraryMainStack: some View {
        VStack {
            if libraryMode != .simple, vm.currentFolder != ShoquizViewModel.docs {
                HStack {
                    if #available(iOS 26.0, *) {
                        Button {
                            vm.navigateUp()
                        } label: {
                            Image(systemName: "chevron.backward")
                        }
                        .buttonStyle(.glass)
                    } else {
                        Button {
                            vm.navigateUp()
                        } label: {
                            Label(vm.currentFolder.lastPathComponent, systemImage: "chevron.backward")
                        }
                        .buttonStyle(.borderless)
                    }
                    
                    Spacer()
                }
                .padding(.horizontal)
            }
            libraryTagBar
            libraryContent
            
            if libraryMode != .simple {
                VStack(spacing: 12) {
                    if !refreshintoolbar {
                        Button("Refresh") {
                            vm.loadFiles()
                        }
                    }
                }
            }
            
            if libraryMode != .simple, #available(iOS 16.0, *) {
                if ShoquizAI.isAvailable && AB && worksheetscanlibrary && !relayout {
                    NavigationLink {
                        WorksheetScannerView()
                    } label: {
                        Text("Scan Document")
                    }
                    .buttonStyle(.borderless)
                }
            }
            
            if libraryMode != .simple, !relayout, apkg {
                if #available(iOS 26.0, *) {
                    Button("File Picker") {
                        showImporter = true
                    }
                    .buttonStyle(.glassProminent)
                } else {
                    Button("File Picker") {
                        showImporter = true
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .background {
            if usesRegularWidthLibraryLayout && usesCompactLibraryListDesign {
                LibraryStripesBackground()
            } else if libraryBackgroundActive && !usesCompactLibraryListDesign {
                LibraryBackgroundView().ignoresSafeArea()
            }
        }
    }

    private var libraryLayer1: some View {
        libraryMainStack
        .navigationTitle(libraryMode == .simple ? "My Quizzes" : "Library")
        
        .modifier(
            LibrarySearchableModifier(
                text: $librarySearchText,
                isEnabled: !usesClassicUI
            )
        )
        
        .modifier(
            TagSheetsModifier(
                tagPickerFile: $tagPickerFile,
                showTagManager: $showTagManager,
                vm: vm
            )
        )
        
        .modifier(
            LibraryToolbarModifier(
                showStore: $showStore,
                showOnlineQuizzes: $showOnlineQuizzes,
                webQuizzesEnabled: webQuizzesEnabled,
                showStats: $showStats,
                showmember: $showmember,
                showSettings: $showSettings,
                showImporter: $showImporter,
                refreshintoolbar: refreshintoolbar,
                AB: AB,
                relayout: relayout,
                worksheetscanlibrary: worksheetscanlibrary,
                debugFakeMembership: debugFakeMembership,
                showGearVariant: showGearVariant,
                apkg: apkg,
                storey: storey,
                glassyscan: glassyscan,
                glassyanki: glassyanki,
                libraryMode: libraryMode,
                vm: vm,
            )
        )
        
        .onReceive(
            NotificationCenter.default.publisher(
                for: .shoquizOpenFile
            )
        ) { note in
            
            guard let fileName =
                    note.userInfo?["fileName"] as? String
            else {
                return
            }
            
            if let match = vm.files.first(
                where: {
                    $0.lastPathComponent == fileName
                }
            ) {
                openInQuiz(match)
            }
        }
        
    }

    // MARK: - Library layers
    // Each layer is a handful of modifiers so the type checker can cope.
    // Bindings and sheet contents are pulled out into their own properties.

    private var shareFileItem: Binding<IdentifiableURL?> {
        Binding<IdentifiableURL?>(
            get: { shareFile.map { IdentifiableURL(url: $0) } },
            set: { shareFile = $0?.url }
        )
    }

    private var moveFileItem: Binding<IdentifiableURL?> {
        Binding<IdentifiableURL?>(
            get: { moveFileTarget.map { IdentifiableURL(url: $0) } },
            set: { moveFileTarget = $0?.url }
        )
    }

    private var renameFolderPresented: Binding<Bool> {
        Binding<Bool>(
            get: { renameFolderTarget != nil },
            set: { if !$0 { renameFolderTarget = nil } }
        )
    }

    private var menuFilePresented: Binding<Bool> {
        Binding<Bool>(
            get: { menuFile != nil },
            set: { if !$0 { menuFile = nil } }
        )
    }

    private var menuFileTitle: String {
        if let file = menuFile {
            return displayName(for: file)
        }
        return ""
    }

    @ViewBuilder
    private var settingsSheet: some View {
#if !targetEnvironment(macCatalyst)
        SettingsView(
            showGearVariant: $showGearVariant,
            worksheetscanlibrary: $worksheetscanlibrary,
            refreshintoolbar: $refreshintoolbar,
            makerredesign: $makerredesign,
            classicKeyboard: classicKeyboard
        )
#else
        SettingsView(
            showGearVariant: $showGearVariant,
            worksheetscanlibrary: $worksheetscanlibrary,
            refreshintoolbar: $refreshintoolbar,
            makerredesign: $makerredesign
        )
#endif
    }

    @ViewBuilder
    private var predefinedLibrarySheet: some View {
        //PredefinedLibraryView(vm: vm)
        RemovedView()
    }

    @ViewBuilder
    private var statsSheet: some View {
        if #available(iOS 16.0, *) {
            NavigationStack {
                RemovedView()
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Done") {
                                showStats = false
                            }
                        }
                    }
            }
        } else {
            NavigationView {
                RemovedView()
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Done") {
                                showStats = false
                            }
                        }
                    }
            }
            .navigationViewStyle(.stack)
        }
    }

    @ViewBuilder
    private var subjectQuizSheet: some View {
        if #available(iOS 16.0, *) {
            SubjectQuizPickerView(
                allowsFreeText: isEffectivelyPlus,
                onSubmit: { subject in
                    showSubjectQuizPicker = false
                    beginSubjectQuiz(subject: subject)
                }
            )
        }
    }

    @ViewBuilder
    private var subjectQuizLoadingOverlay: some View {
        if isGeneratingSubjectQuiz {
            ZStack {
                Color.black.opacity(0.3)
                    .ignoresSafeArea()

                VStack(spacing: 12) {
                    ProgressView()
                    Text("Building your quiz…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(24)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20))
            }
        }
    }

    @ViewBuilder
    private func libraryMenuButtons(for file: URL) -> some View {
        if !ankimode {
            Button("Open in Quiz") {
                openInQuiz(file)
            }
        }
        if !teacherMode && !studyflashcards {
            Button("Open in Study") {
                openInAnswerKey(file)
            }
        }
        if !teacherMode && studyflashcards {
            Button("Open in Study") {
              openInStudy(file)
            }
        }
        if !teacherMode, #available(iOS 16.0, *), ShoquizAI.isAvailable {
            Button("Open in Voice") {
                openInVoice(file)
            }
            
        }

        if teacherMode {
            Button("Answer Key") {
                openInAnswerKey(file)
            }
            Button("Host in classroom") {
                if let q = try? ClassroomQuiz.load(url: file) { hostQuiz = q }
            }
            
        }
        if teacherMode, !isDirectoryURL(file) {
            Button("Send to Nearby…") {
                sendShareFile = file
            }
        }

    }

    private func isDirectoryURL(_ url: URL) -> Bool {
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey])
        return values?.isDirectory == true
    }

    private var libraryLayer2: some View {
        libraryLayer1
            .sheet(isPresented: $showStore) {
                ShoquizPlusView()
            }
            .sheet(isPresented: $showSettings) {
                settingsSheet
            }
            .sheet(isPresented: $showOnlineQuizzes) {
                OnlineQuizzesView(
                    applyStyle: { file, quiz in applyOnlineQuizStyle(to: file, quiz: quiz) },
                    onAdded: { vm.loadFiles() }
                )
            }
    }

    private var libraryLayer2b: some View {
        libraryLayer2
            .sheet(isPresented: $showmember) {
                predefinedLibrarySheet
            }
            .sheet(isPresented: $filepci) {
                predefinedLibrarySheet
            }
    }

    private var libraryLayer2c: some View {
        libraryLayer2b
            .sheet(isPresented: $showStats) {
                statsSheet
            }
    }

    private var libraryLayer2d: some View {
        libraryLayer2c
            .sheet(item: shareFileItem) { wrapped in
                ShareSheet(items: [wrapped.url])
            }
            .sheet(item: moveFileItem) { wrapped in
                MoveToFolderView(file: wrapped.url, vm: vm)
            }
    }

    private var libraryLayer3: some View {
        libraryLayer2d
            .sheet(isPresented: $showSubjectQuizPicker) {
                subjectQuizSheet
            }
            .overlay {
                subjectQuizLoadingOverlay
            }
            .alert("Couldn't Build Quiz", isPresented: $subjectQuizFailed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("No relevant questions were found for that subject, or on-device intelligence isn't available on this device right now.")
            }
    }

    private var libraryLayer3b: some View {
        libraryLayer3
            .alert("New Folder", isPresented: $showNewFolderAlert) {
                TextField("Folder Name", text: $newFolderName)
                Button("Cancel", role: .cancel) {}
                Button("Create") {
                    vm.createFolder(named: newFolderName)
                }
            } message: {
                Text("Enter a name for the new folder.")
            }
            .alert("Rename Folder", isPresented: renameFolderPresented) {
                TextField("Folder Name", text: $renameFolderName)
                Button("Cancel", role: .cancel) { renameFolderTarget = nil }
                Button("Rename") {
                    if let folder = renameFolderTarget {
                        vm.renameFolder(folder, to: renameFolderName)
                    }
                    renameFolderTarget = nil
                }
            }
    }

    private var libraryLayer4: some View {
        // Projects open as a full board, not a popup.
        libraryLayer3b
            .modifier(
                ProjectSheetsModifier(
                    showNewProjectAlert: $showNewProjectAlert,
                    newProjectName: $newProjectName,
                    renameProjectTarget: $renameProjectTarget,
                    renameProjectName: $renameProjectName,
                    openProject: $openProject,
                    vm: vm,
                    openInQuiz: openInQuiz,
                    openInStudy: openInStudy,
                    onProjectsChanged: refreshProjects
                )
            )
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: importTypes,
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    vm.loadFileAtURL(url)
                case .failure(let error):
                    print("Import failed:", error)
                }
            }
    }

    private var libraryNavigationContent: some View {
        libraryLayer4
            .confirmationDialog(
                menuFileTitle,
                isPresented: menuFilePresented,
                presenting: menuFile
            ) { file in
                libraryMenuButtons(for: file)
            }
    }
    // MARK: Study
    
    @AppStorage("studyflashcards")
    var studyflashcards: Bool = false
    
    private func studyAnswerText(for q: Question) -> String {
        if q.type.contains("blank") {
            return q.blank?.first ?? ""
        } else if q.type.contains("html") {
            return q.refrence?.first ?? ""
        } else {
            return "\(q.checkanswers?.first ?? "") \(q.answers?.first ?? "")"
        }
    }
    
    @ViewBuilder
    var studyContent: some View {
        
        if let data = vm.data {
            
            let studyQuestions = data.questions.filter {
                !$0.value.type.contains("explain")
            }
            
            if studyflashcards {
                
                // MARK: Flashcards
                
                
                
                
                TabView {
                    ForEach(
                        studyQuestions.keys.sorted(),
                        id: \.self
                    ) { key in
                        
                        if let q = studyQuestions[key] {
                            
                            let isFlipped = flippedCards.contains(key)
                            
                            ZStack {
                                // QUESTION SIDE
                                VStack(spacing: 20) {
                                    
                                    Text("Question")
                                        .font(.caption.bold())
                                        .foregroundStyle(.secondary)
                                    
                                    Text(key)
                                        .font(.title2.bold())
                                        .multilineTextAlignment(.center)
                                    if let media = q.media {
                                        QuestionMediaView(media: media)
                                            .padding(.horizontal)
                                    }
                                    if let image = vm.imageForCurrentQuestion() {
                                        
                                        Image(uiImage: image)
                                            .resizable()
                                            .scaledToFit()
                                            .frame(maxHeight: 250)
                                            .clipShape(
                                                RoundedRectangle(
                                                    cornerRadius: 20
                                                )
                                            )
                                    }
                                }
                                .opacity(isFlipped ? 0 : 1)
                                
                                // ANSWER SIDE
                                VStack(spacing: 20) {
                                    
                                    Text("Answer")
                                        .font(.caption.bold())
                                        .foregroundStyle(.secondary)
                                    
                                    Text(studyAnswerText(for: q))
                                        .font(.title3)
                                        .multilineTextAlignment(.center)
                                        .padding()
                                }
                                .opacity(isFlipped ? 1 : 0)
                                .rotation3DEffect(
                                    .degrees(180),
                                    axis: (x: 0, y: 1, z: 0)
                                )
                            }
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 400)
                            .padding()
                            .background(.regularMaterial)
                            .clipShape(
                                RoundedRectangle(
                                    cornerRadius: 28
                                )
                            )
                            .padding()
                            .rotation3DEffect(
                                .degrees(isFlipped ? 180 : 0),
                                axis: (x: 0, y: 1, z: 0)
                            )
                            .contentShape(Rectangle())
                            .onTapGesture {
                                withAnimation(
                                    .spring(
                                        response: 0.5,
                                        dampingFraction: 0.75
                                    )
                                ) {
                                    if isFlipped {
                                        flippedCards.remove(key)
                                    } else {
                                        flippedCards.insert(key)
                                    }
                                }
                            }
                        }
                    }
                }
                .tabViewStyle(
                    .page(
                        indexDisplayMode: .always
                    )
                )
                
            } else {
                
                // MARK: List
                
                List {
                    ForEach(
                        studyQuestions.keys.sorted(),
                        id: \.self
                    ) { key in
                        
                        if let q = studyQuestions[key] {
                            
                            Section(key) {
                                
                                if let image =
                                    vm.imageForCurrentQuestion() {
                                    
                                    Image(uiImage: image)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(maxHeight: 250)
                                        .clipShape(
                                            RoundedRectangle(
                                                cornerRadius: 20
                                            )
                                        )
                                        .padding(.horizontal)
                                }
                                if let media = q.media {
                                    QuestionMediaView(media: media)
                                }
                                Text(studyAnswerText(for: q))
                            }
                        }
                    }
                }
            }
            
        } else {
            
            Group {
                if #available(iOS 17.0, *) {
                    
                    ContentUnavailableView(
                        "No Quiz Loaded",
                        systemImage: "book"
                    )
                    
                } else {
                    
                    VStack(spacing: 12) {
                        
                        Image(systemName: "book")
                            .font(.system(size: 40))
                            .foregroundStyle(.secondary)
                        
                        Text("No Quiz Loaded")
                            .font(.headline)
                        
                        Text("Load a quiz from the Library.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(
                        maxWidth: .infinity,
                        maxHeight: .infinity
                    )
                    .padding()
                }
            }
        }
    }
    
    // MARK: Start card

    @ViewBuilder
    var quizStartScreen: some View {
        if simpleMode {
            simpleQuizStartScreen
        } else {
            normalQuizStartScreen
        }
    }

    @ViewBuilder
    private var simpleQuizStartScreen: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "gamecontroller.fill")
                .font(.system(size: 70))
                .foregroundStyle(Color.accentColor)

            Text(vm.selectedFile.map(displayName(for:)) ?? "Quiz")
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            Text("\(vm.questions.count) question\(vm.questions.count == 1 ? "" : "s")")
                .font(.system(size: 20, design: .rounded))
                .foregroundStyle(.secondary)

            Spacer()

            Button {
                vm.shuffleQuestions = true
                vm.timerEnabled = false
                vm.startQuiz()
            } label: {
                Text("Start! 🚀")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.horizontal, 40)
            .padding(.bottom, 40)
            .disabled(vm.questions.isEmpty)
        }
    }

    private var normalQuizStartScreen: some View {
        VStack(spacing: 0) {

            VStack(spacing: 8) {
                Text(vm.selectedFile.map(displayName(for:)) ?? "Quiz")
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)

                Text("\(vm.selectedQuestionCount) question\(vm.selectedQuestionCount == 1 ? "" : "s")")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 24)
            .padding(.bottom, 8)

            Form {

                if vm.hasGroups {
                    Section(
                        header: Text("Groups"),
                        footer: Text("Long-press a group to do only that one.")
                    ) {
                        ForEach(vm.availableGroups, id: \.self) { g in
                            Toggle(isOn: groupBinding(g)) {
                                HStack {
                                    Text(g.isEmpty ? "Ungrouped" : g)
                                    Spacer()
                                    Text("\(vm.count(in: g))")
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .contextMenu {
                                Button("Only This Group") {
                                    vm.skippedGroups = Set(vm.availableGroups).subtracting([g])
                                }
                            }
                        }

                        HStack {
                            Button("All") { vm.skippedGroups = [] }
                            Spacer()
                            Button("None") { vm.skippedGroups = Set(vm.availableGroups) }
                        }
                        .buttonStyle(.borderless)

                        Toggle("Results After Each Group", isOn: $vm.resultsPerGroup)
                    }
                }

                Toggle("Shuffle Questions", isOn: $vm.shuffleQuestions)

                Toggle("Enable Timer", isOn: $vm.timerEnabled)

                if vm.timerEnabled {
                    Picker("Duration", selection: $vm.timerOption) {
                        ForEach(ShoquizViewModel.TimerOption.allCases, id: \.self) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)

                    if vm.timerOption == .custom {
                        Stepper(
                            "\(vm.customTimerMinutes) minute\(vm.customTimerMinutes == 1 ? "" : "s")",
                            value: $vm.customTimerMinutes,
                            in: 1...180
                        )
                    }
                }

                Toggle("Exam Lock", isOn: $vm.cramMode)
            }

            if #available(iOS 26.0, *) {
                Button {
                    vm.startGroupedQuiz()
                } label: {
                    Text("Start Quiz")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .padding(.horizontal, 40)
                .padding(.bottom, 24)
                .disabled(vm.selectedQuestionCount == 0)
            } else {
                Button {
                    vm.startGroupedQuiz()
                } label: {
                    Text("Start Quiz")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal, 40)
                .padding(.bottom, 24)
                .disabled(vm.selectedQuestionCount == 0)
            }
        }
    }

    private func groupBinding(_ g: String) -> Binding<Bool> {
        Binding(
            get: { !vm.skippedGroups.contains(g) },
            set: { on in
                if on { vm.skippedGroups.remove(g) }
                else { vm.skippedGroups.insert(g) }
            }
        )
    }
    // MARK: - TAPTIC ENGINE
    
    private func answerTapHaptic() {
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.prepare()
        generator.impactOccurred()
    }
    
    private func answerSuccessHaptic() {
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(.success)
    }
    
    
    private func submitTapped() {
        let previousResultCount = vm.results.count
        withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) {
            vm.submit()
        }
        guard engagement, vm.results.count > previousResultCount, let result = vm.results.last else { return }
        
        if result.isCorrect {
            answerSuccessHaptic()
            showCorrectBurst = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                showCorrectBurst = false
            }
        } else {
            withAnimation(.default) {
                wrongShake = 12
            }
            withAnimation(.spring(response: 0.25, dampingFraction: 0.3).delay(0.05)) {
                wrongShake = 0
            }
        }
    }
    
    
    
    private func makeGroupRecap(finishedIndex: Int) -> GroupRecap {
        let name = vm.groupName(of: vm.questions[finishedIndex].1)

        var groupOfKey: [String: String] = [:]
        for (key, q) in vm.questions { groupOfKey[key] = vm.groupName(of: q) }

        let rs = vm.results.filter { groupOfKey[$0.question] == name }

        return GroupRecap(
            name: name.isEmpty ? "Ungrouped" : name,
            correct: rs.filter(\.isCorrect).count,
            total: rs.count,
            missed: rs.filter { !$0.isCorrect }.map {
                MissedLine(question: $0.question,
                           answer: $0.correctAnswers.joined(separator: ", "))
            }
        )
    }
    
    // MARK: - Teach Me

    @ViewBuilder
    private var teachMeButton: some View {
        if #available(iOS 16.0, *), !simpleMode, ShoquizAI.isAvailable, isEffectivelyPlus {
            Button {
                showTeachMe = true
            } label: {
                Label("Teach Me", systemImage: "sparkles")
            }
            .shoquizGlassButtonStyle()
            .padding(.bottom, 8)
        }
    }

    
    /// Next upcoming exam tied to the quiz that's open, or nil.
    /// Exams whose day has passed are ignored.
    private func teachMeExamDate() -> Date? {
        guard let file = vm.selectedFile?.lastPathComponent else { return nil }

        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())

        return ExamPlannerViewModel().exams
            .filter { $0.quizFileName == file }
            .map(\.examDate)
            .filter { cal.startOfDay(for: $0) >= today }
            .min()
    }
    
    @ViewBuilder
    private var teachMeSheet: some View {
        if #available(iOS 16.0, *) {
            TeachMeView(
            missed: teachMeItems(),
            whole: teachMeWholeQuizItems(),
            startWith: .missed,
            quizTitle: teachMeTitle,
            userName: myDisplayName,
            examDate: teachMeExamDate()
            )
        }
    }

    @ViewBuilder
    private var teachMeFullScreen: some View {
        if #available(iOS 16.0, *) {
            TeachMeView(
            missed: teachMeItems(),
            whole: teachMeWholeQuizItems(),
            startWith: .missed,
            quizTitle: teachMeTitle,
            userName: myDisplayName,
            examDate: teachMeExamDate()
            )
        }
    }

    private var teachMeTitle: String {
        vm.wlpMode
        ? "All Quizzes"
        : (vm.selectedFile.map(displayName(for:)) ?? "this quiz")
    }

    private func teachMeCorrectAnswer(_ q: Question) -> String {
        if q.type.contains("blank") {
            return (q.blank ?? []).joined(separator: ", ")
        }
        if q.type.contains("html") {
            return q.refrence?.first ?? ""
        }
        if q.type.contains("typed") || q.type.contains("explain") {
            return (q.answers ?? []).joined(separator: ", ")
        }
        return (q.checkanswers ?? [])
            .flatMap { $0.split(separator: ",") }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
    }

    private func teachMeWholeQuizItems() -> [TeachMeItem] {
        (vm.data?.questions ?? [:])
            .sorted { $0.key < $1.key }
            .map { entry in
                TeachMeItem(
                    question: teachMePrompt(entry.value, fallback: entry.key),
                    yourAnswer: nil,
                    correctAnswer: teachMeCorrectAnswer(entry.value)
                )
            }
            .filter { !$0.correctAnswer.isEmpty }
    }

    private func teachMeSavedMissedItems() -> [TeachMeItem] {
        guard let file = vm.selectedFile,
              let all = vm.data?.questions else { return [] }

        let keys = Set(
            UserDefaults.standard.stringArray(
                forKey: "teachMeMissed-\(file.lastPathComponent)"
            ) ?? []
        )
        guard !keys.isEmpty else { return [] }

        return all
            .filter { keys.contains($0.key) }
            .sorted { $0.key < $1.key }
            .map { entry in
                TeachMeItem(
                    question: teachMePrompt(entry.value, fallback: entry.key),
                    yourAnswer: nil,
                    correctAnswer: teachMeCorrectAnswer(entry.value)
                )
            }
            .filter { !$0.correctAnswer.isEmpty }
    }

    func openInTeachMe(_ file: URL) {
        vm.selectedFile = file
        vm.loadFileAtURL(file)
        if #available(iOS 16.0, *) {
            activeMode = .teachMe(file)
        }
    }
    
    private func teachMePrompt(_ q: Question?, fallback: String) -> String {
        guard let q else { return fallback }
        if q.type.contains("blank") {
            return (q.start?.first ?? "") + " ____ " + (q.end?.first ?? "")
        }
        return q.prompts.first ?? fallback
    }

    private func teachMeItems() -> [TeachMeItem] {
        vm.results
            .filter { !$0.isCorrect }
            .map { r in
                let q = vm.data?.questions[r.question]
                return TeachMeItem(
                    question: teachMePrompt(q, fallback: r.question),
                    yourAnswer: r.userAnswer,
                    correctAnswer: r.correctAnswers.joined(separator: ", ")
                )
            }
    }
    
    // MARK: QUIZ

    private var quizProgressHeader: some View {
        let current = min(vm.currentIndex + 1, vm.questions.count)
        let total = vm.questions.count
        let progress = Double(vm.currentIndex) / Double(total)

        return VStack(spacing: 8) {
            HStack {
                if #available(iOS 16.0, *) {
                    Text("\(current)")
                        .font(.headline)
                        .contentTransition(.numericText())
                        .animation(.spring, value: vm.currentIndex)
                } else {
                    Text("\(current)")
                        .font(.headline)
                        .animation(.spring, value: vm.currentIndex)
                }

                Spacer()

                Text("\(total)")
                    .font(.headline)
            }

            if vm.timerActive && !simpleMode {
                Text(String(format: "%02d:%02d", vm.timeRemaining / 60, vm.timeRemaining % 60))
                    .font(.title3.monospacedDigit().bold())
                    .foregroundStyle(vm.timeRemaining <= 30 ? .red : .primary)
                    .scaleEffect(engagement && vm.timeRemaining <= 10 ? 1.1 : 1.0)
                    .animation(
                        engagement && vm.timeRemaining <= 10
                        ? .easeInOut(duration: 0.5).repeatForever(autoreverses: true)
                        : .default,
                        value: vm.timeRemaining <= 10
                    )
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.tertiary)

                    Capsule()
                        .fill(
                            engagement
                            ? AnyShapeStyle(
                                LinearGradient(
                                    colors: [.accentColor, .accentColor.opacity(0.6)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            : AnyShapeStyle(.accent)
                        )
                        .frame(width: geo.size.width * progress)
                        .shadow(
                            color: engagement ? .accentColor.opacity(0.5) : .clear,
                            radius: engagement ? 6 : 0
                        )
                        .animation(.spring(response: 0.5, dampingFraction: 0.8), value: vm.currentIndex)
                }
            }
            .frame(height: engagement ? 12 : 10)
        }
        .padding(.horizontal)
    }

    private var quizBlankAnswerField: some View {
        TextField("Fill in the blank", text: $vm.userAnswer)
            .textFieldStyle(.roundedBorder)
            .frame(width: 300)
            .focused($focus, equals: .answer)
            .submitLabel(.done)
            .onSubmit { submitTapped() }
    }

    private func quizQuestionPresentation(for question: Question) -> some View {
        let customFormat = customQuestionFormat(for: question)
        return VStack(spacing: 20) {
            if let customFormat {
                customLayoutRegions(elements: customFormat.layout.filter {
                    [.prompt, .instructions, .media].contains($0.kind)
                }) { element in
                    customQuestionPresentationElement(element, question: question, format: customFormat)
                }
            } else {
                if let image = vm.imageForCurrentQuestion() {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 250)
                        .clipShape(RoundedRectangle(cornerRadius: 20))
                        .shadow(
                            color: .black.opacity(engagement ? 0.15 : 0),
                            radius: engagement ? 10 : 0,
                            y: engagement ? 4 : 0
                        )
                        .padding(.horizontal)
                }

                if let media = question.media {
                    QuestionMediaView(media: media)
                        .id(vm.currentIndex)
                        .padding(.horizontal)
                }

                Group {
                    if question.type.contains("blank") {
                        (
                            Text(question.start?.first ?? "")
                            + Text("  ▁▁▁▁▁  ").foregroundColor(.accentColor)
                            + Text(question.end?.first ?? "")
                        )
                    } else {
                        Text(question.prompts.first ?? "")
                    }
                }
                .font(simpleMode ? .system(size: 34, weight: .bold, design: .rounded) : .title2)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            }
        }
    }

    private func customQuestionFormat(for question: Question) -> CustomQuestionFormat? {
        guard let id = question.customFormatID else { return nil }
        return vm.data?.customQuestionFormats?.first { $0.id == id }
    }

    @ViewBuilder
    private func customQuestionPresentationElement(_ element: CustomQuestionLayoutElement,
                                                   question: Question,
                                                   format: CustomQuestionFormat) -> some View {
        switch element.kind {
        case .prompt:
            Text(question.prompts.first ?? "")
                .font(simpleMode ? .system(size: 34, weight: .bold, design: .rounded) : .title2)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        case .instructions:
            if !format.instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(format.instructions)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
        case .media:
            VStack(spacing: 10) {
                if let image = vm.imageForCurrentQuestion() {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 250)
                        .clipShape(RoundedRectangle(cornerRadius: 20))
                        .padding(.horizontal)
                }
                if let media = question.media {
                    QuestionMediaView(media: media)
                        .id(vm.currentIndex)
                        .padding(.horizontal)
                }
            }
        case .answer, .choices, .movableItems, .targetPositions:
            EmptyView()
        }
    }

    private func customLayoutRegions<Content: View>(
        elements: [CustomQuestionLayoutElement],
        @ViewBuilder content: @escaping (CustomQuestionLayoutElement) -> Content
    ) -> some View {
        VStack(spacing: 12) {
            customLayoutRegion(.top, elements: elements, content: content)
            HStack(alignment: .top, spacing: 8) {
                customLayoutRegion(.leading, elements: elements, content: content)
                customLayoutRegion(.center, elements: elements, content: content)
                customLayoutRegion(.trailing, elements: elements, content: content)
            }
            customLayoutRegion(.bottom, elements: elements, content: content)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func customLayoutRegion<Content: View>(
        _ region: CustomQuestionLayoutRegion,
        elements: [CustomQuestionLayoutElement],
        @ViewBuilder content: @escaping (CustomQuestionLayoutElement) -> Content
    ) -> some View {
        let positioned = elements.filter { $0.region == region }
        if !positioned.isEmpty {
            VStack(spacing: 10) {
                ForEach(positioned) { element in
                    content(element)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func quizAnswerInput(
        for question: Question,
        key questionKey: String
    ) -> some View {
        VStack(spacing: 20) {
            if teacherMode && teacherShowAnswers {
                TeacherAnswerBox(question: question)
            }

            Group {
                if let format = customQuestionFormat(for: question) {
                    customResponseInput(for: question, key: questionKey, format: format)
                } else if question.type.contains("explain") {
                    if #available(iOS 26.0, *) {
                        TextEditor(text: $vm.userAnswer)
                            .frame(width: 300, height: 150)
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .background(.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                            .overlay(
                                Group {
                                    if vm.userAnswer.isEmpty {
                                        Text("Explain your answer")
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 8)
                                            .allowsHitTesting(false)
                                    }
                                },
                                alignment: .topLeading
                            )
                            .focused($focus, equals: .answer)
                            .modifier(ReturnSubmit(mode: .plain) { submitTapped() })
                    } else {
                        TextEditor(text: $vm.userAnswer)
                            .frame(width: 300, height: 150)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(Color.secondary.opacity(0.3))
                            )
                            .overlay(
                                Group {
                                    if vm.userAnswer.isEmpty {
                                        Text("Explain your answer")
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 8)
                                            .allowsHitTesting(false)
                                    }
                                },
                                alignment: .topLeading
                            )
                            .focused($focus, equals: .answer)
                            .modifier(ReturnSubmit(mode: .plain) { submitTapped() })
                    }
                } else if question.type.contains("typed") {
                    TextField("Answer", text: $vm.userAnswer)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 300)
                        .focused($focus, equals: .answer)
                        .submitLabel(.done)
                        .onSubmit { submitTapped() }
                } else if question.type.contains("blank") {
                    quizBlankAnswerField
                } else if question.type.contains("html") {
                    VStack(spacing: 10) {
                        TextEditor(text: $vm.userAnswer)
                            .font(.system(.body, design: .monospaced))
                            .frame(width: 300, height: 200)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(Color.secondary.opacity(0.3))
                            )
                            .overlay(
                                Group {
                                    if vm.userAnswer.isEmpty {
                                        Text("Write your HTML/CSS/JS here")
                                            .foregroundStyle(.secondary)
                                            .padding(8)
                                            .allowsHitTesting(false)
                                    }
                                },
                                alignment: .topLeading
                            )
                            .focused($focus, equals: .answer)
                            .modifier(ReturnSubmit(mode: .command) { submitTapped() })

                        Button {
                            showHTMLPreview = true
                        } label: {
                            Label("Run", systemImage: "play.fill")
                        }
                        .buttonStyle(.bordered)
                        .disabled(
                            vm.userAnswer
                                .trimmingCharacters(in: .whitespacesAndNewlines)
                                .isEmpty
                        )
                    }
                } else {
                    let options: [String] = {
                        shuffledOptions(
                            vm.choiceOptions(for: question, key: questionKey),
                            prompt: question.prompts.first ?? ""
                        )
                    }()

                    VStack(spacing: simpleMode ? 20 : 12) {
                        ForEach(Array(options.enumerated()), id: \.element) { index, option in
                            let isSelected = vm.userAnswer == option

                            Group {
                                if isSelected {
                                    Button {
                                        withAnimation(.spring(response: 0.35, dampingFraction: 0.65)) {
                                            vm.userAnswer = option
                                        }
                                        if engagement { answerTapHaptic() }
                                    } label: {
                                        HStack {
                                            Text(option)
                                                .font(simpleMode ? .system(size: 24, weight: .semibold, design: .rounded) : .body)
                                                .frame(maxWidth: .infinity)
                                            Spacer()
                                            if engagement {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .transition(.scale.combined(with: .opacity))
                                            }
                                        }
                                    }
                                    .buttonStyle(PulseSubmitStyle())
                                    .controlSize(simpleMode ? .large : .regular)
                                } else if #available(iOS 26.0, *) {
                                    Button {
                                        withAnimation(.spring(response: 0.35, dampingFraction: 0.65)) {
                                            vm.userAnswer = option
                                        }
                                        if engagement { answerTapHaptic() }
                                    } label: {
                                        HStack {
                                            Text(option)
                                                .font(simpleMode ? .system(size: 24, weight: .semibold, design: .rounded) : .body)
                                                .frame(maxWidth: .infinity)
                                            Spacer()
                                        }
                                    }
                                    .buttonStyle(.glass)
                                    .controlSize(simpleMode ? .large : .regular)
                                } else {
                                    Button {
                                        withAnimation(.spring(response: 0.35, dampingFraction: 0.65)) {
                                            vm.userAnswer = option
                                        }
                                        if engagement { answerTapHaptic() }
                                    } label: {
                                        HStack {
                                            Text(option)
                                                .font(simpleMode ? .system(size: 24, weight: .semibold, design: .rounded) : .body)
                                                .frame(maxWidth: .infinity)
                                            Spacer()
                                        }
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(simpleMode ? .large : .regular)
                                }
                            }
                            .scaleEffect(engagement && isSelected ? 1.03 : 1.0)
                            .opacity(engagement ? (optionsAppeared ? 1 : 0) : 1)
                            .offset(y: engagement ? (optionsAppeared ? 0 : 12) : 0)
                            .animation(
                                engagement
                                ? .spring(response: 0.4, dampingFraction: 0.75).delay(Double(index) * 0.06)
                                : .default,
                                value: optionsAppeared
                            )
                        }
                    }
                    .padding(.horizontal)
                    .onAppear {
                        currentOptions = options
                        optionsAppeared = false
                        withAnimation { optionsAppeared = true }
                    }
                    .onChange(of: vm.currentIndex) { _ in
                        optionsAppeared = false
                        withAnimation { optionsAppeared = true }
                    }
                }
            }
        }
    }

    private func customResponseInput(for question: Question,
                                     key questionKey: String,
                                     format: CustomQuestionFormat) -> some View {
        let responseItems = format.layout.filter {
            [.answer, .choices, .movableItems, .targetPositions].contains($0.kind)
        }
        return customLayoutRegions(elements: responseItems) { element in
            customResponseElement(element, question: question, key: questionKey, format: format)
        }
    }

    @ViewBuilder
    private func customResponseElement(_ element: CustomQuestionLayoutElement,
                                       question: Question,
                                       key questionKey: String,
                                       format: CustomQuestionFormat) -> some View {
        switch element.kind {
        case .answer:
            TextField("Answer", text: $vm.userAnswer)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 360)
                .focused($focus, equals: .answer)
                .submitLabel(.done)
                .onSubmit { submitTapped() }
        case .choices:
            customChoiceOptions(for: question, key: questionKey)
        case .movableItems:
            customPositionItems(for: question, format: format)
        case .targetPositions:
            customPositionTargets(for: question, format: format)
        case .prompt, .instructions, .media:
            EmptyView()
        }
    }

    private func customChoiceOptions(for question: Question, key questionKey: String) -> some View {
        let options = shuffledOptions(
            vm.choiceOptions(for: question, key: questionKey),
            prompt: question.prompts.first ?? ""
        )
        var seenOptions = Set<String>()
        let uniqueOptions = options.filter { seenOptions.insert($0).inserted }
        return VStack(spacing: simpleMode ? 18 : 10) {
            ForEach(uniqueOptions, id: \.self) { option in
                let isSelected = vm.userAnswer == option
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.65)) {
                        vm.userAnswer = option
                    }
                    if engagement { answerTapHaptic() }
                } label: {
                    HStack(spacing: 10) {
                        Text(option)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.caption.weight(.bold))
                        }
                    }
                    .font(simpleMode ? .system(size: 22, weight: .semibold, design: .rounded) : .body)
                    .padding(.vertical, 4)
                }
                .buttonStyle(.bordered)
                .controlSize(simpleMode ? .large : .regular)
                .tint(.accentColor)
                .accessibilityLabel("\(option)\(isSelected ? ", selected" : "")")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal)
        .onAppear { currentOptions = uniqueOptions }
    }

    private func customPositionItems(for question: Question,
                                     format: CustomQuestionFormat) -> some View {
        let placements = question.customPlacements ?? []
        let columns = [GridItem(.adaptive(minimum: 100), spacing: 8)]
        return VStack(alignment: .leading, spacing: 12) {
            Text("Items to move")
                .font(.headline)
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(placements) { placement in
                    customPositionToken(placement.item)
                }
            }

            ForEach(placements) { placement in
                Picker("Position for \(placement.item)",
                       selection: positionSelectionBinding(for: placement.item)) {
                    Text("Choose position").tag("")
                    ForEach(format.targetPositions) { target in
                        Text(target.name).tag(target.id)
                    }
                }
                .pickerStyle(.menu)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
    }

    @ViewBuilder
    private func customPositionToken(_ item: String) -> some View {
        let token = Text(item)
            .font(.body.weight(.medium))
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 42)
            .padding(.horizontal, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.accentColor.opacity(0.14))
            )
            .accessibilityLabel("Movable item: \(item)")

        if #available(iOS 16.0, *) {
            token.draggable(item)
        } else {
            token
        }
    }

    private func customPositionTargets(for question: Question,
                                       format: CustomQuestionFormat) -> some View {
        return VStack(alignment: .leading, spacing: 10) {
            Text("Target positions")
                .font(.headline)
            ForEach(format.targetPositions) { target in
                customPositionTarget(target, question: question)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
    }

    @ViewBuilder
    private func customPositionTarget(_ target: CustomQuestionTargetPosition, question: Question) -> some View {
        let placedItems = vm.userPlacements
            .filter { $0.value == target.id }
            .map(\.key)
            .sorted()
        let content = VStack(alignment: .leading, spacing: 6) {
            Label(target.name, systemImage: "mappin.and.ellipse")
                .font(.subheadline.weight(.semibold))
            Text(placedItems.isEmpty ? "Drop items here" : placedItems.joined(separator: ", "))
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.secondary.opacity(0.09))
        )
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(target.name), \(placedItems.isEmpty ? "empty target" : "contains \(placedItems.joined(separator: ", "))")")

        if #available(iOS 16.0, *) {
            content.dropDestination(for: String.self) { droppedItems, _ in
                guard let item = droppedItems.first,
                      question.customPlacements?.contains(where: { $0.item == item }) == true else {
                    return false
                }
                vm.userPlacements[item] = target.id
                return true
            }
        } else {
            content
        }
    }

    private func positionSelectionBinding(for item: String) -> Binding<String> {
        Binding(
            get: { vm.userPlacements[item] ?? "" },
            set: { position in
                if position.isEmpty {
                    vm.userPlacements.removeValue(forKey: item)
                } else {
                    vm.userPlacements[item] = position
                }
            }
        )
    }

    private func quizQuestionAndAnswerCard(for question: Question, key questionKey: String) -> some View {
        VStack(spacing: 20) {
            if let format = customQuestionFormat(for: question) {
                customQuestionCardContent(for: question, key: questionKey, format: format)
            } else {
                quizQuestionPresentation(for: question)
                quizAnswerInput(for: question, key: questionKey)
            }
        }
        .id(vm.currentIndex)
        .onAppear {
            let textType = isTextType(question.type)
            DispatchQueue.main.async { focus = textType ? .answer : .quiz }
        }
        .transition(engagement ? cardTransition : .identity)
        .offset(x: wrongShake)
    }

    private func customQuestionCardContent(for question: Question,
                                           key questionKey: String,
                                           format: CustomQuestionFormat) -> some View {
        VStack(spacing: 20) {
            if teacherMode && teacherShowAnswers {
                TeacherAnswerBox(question: question)
            }

            customLayoutRegions(elements: format.layout) { element in
                switch element.kind {
                case .prompt, .instructions, .media:
                    customQuestionPresentationElement(element, question: question, format: format)
                case .answer, .choices, .movableItems, .targetPositions:
                    customResponseElement(element, question: question, key: questionKey, format: format)
                }
            }
        }
    }

    private var quizSubmitControl: some View {
        Group {
            if engagement {
                Button(simpleMode ? "Check! ✅" : "Submit") {
                    submitTapped()
                }
                .classicButtonTone(.success)
                .buttonStyle(PulseSubmitStyle())
                .controlSize(simpleMode ? .large : .regular)
            } else if #available(iOS 26.0, *) {
                Button(simpleMode ? "Check! ✅" : "Submit") {
                    submitTapped()
                }
                .classicButtonTone(.success)
                .buttonStyle(.glassProminent)
                .controlSize(simpleMode ? .large : .regular)
            } else {
                Button(simpleMode ? "Check! ✅" : "Submit") {
                    submitTapped()
                }
                .classicButtonTone(.success)
                .buttonStyle(.bordered)
                .controlSize(simpleMode ? .large : .regular)
            }
        }
        .overlay {
            if engagement && showCorrectBurst {
                CorrectBurstView()
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
    }
#if !targetEnvironment(macCatalyst)
    @available(iOS 27.1, *)
    private func hasHorizontalDivision(in geometry: GeometryProxy) -> Bool {
        geometry.reservedRegions(kind: .division).contains { region in
            region.isActive && region.frame.width > region.frame.height
        }
    }
   

    @available(iOS 27.1, *)
    private func laptopPoseQuizLayout(for question: Question, key questionKey: String) -> some View {
        let textEntryQuestion = isTextType(question.type)
        let customFormat = customQuestionFormat(for: question)

        return ArrangementView {
            VStack(spacing: 12) {
                ScrollView {
                    VStack(spacing: 20) {
                        quizProgressHeader
                        if let customFormat {
                            customQuestionCardContent(for: question, key: questionKey, format: customFormat)
                        } else {
                            quizQuestionPresentation(for: question)

                            if textEntryQuestion {
                                quizAnswerInput(for: question, key: questionKey)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                }

                quizSubmitControl
                    .padding(.horizontal)
                    .padding(.bottom)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } secondary: {
            if textEntryQuestion || customFormat != nil {
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            } else {
                ScrollView {
                    quizAnswerInput(for: question, key: questionKey)
                        .frame(maxWidth: .infinity)
                        .padding()
                }
            }
        }
        .arrangementViewStyle(.split.axes(.vertical))
        .id(vm.currentIndex)
        .onAppear {
            let textType = isTextType(question.type)
            DispatchQueue.main.async { focus = textType ? .answer : .quiz }
        }
        .transition(engagement ? cardTransition : .identity)
        .offset(x: wrongShake)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
#endif
    @ViewBuilder
    var quizBody: some View {
        GeometryReader { geometry in
            VStack(spacing: 20) {

                if !vm.questions.isEmpty {
                    if vm.currentIndex < vm.questions.count {
                        #if !targetEnvironment(macCatalyst)
                        if #available(iOS 27.1, *), hasHorizontalDivision(in: geometry) {
                            EmptyView()
                        } else {
                            quizProgressHeader
                        }
                        #else
                        quizProgressHeader
                        #endif
                    } else {
                        quizProgressHeader
                    }
                }

                if vm.currentIndex < vm.questions.count {

                    let (qKey, q) = vm.questions[vm.currentIndex]

#if !targetEnvironment(macCatalyst)
if #available(iOS 27.1, *), hasHorizontalDivision(in: geometry) {
    laptopPoseQuizLayout(for: q, key: qKey)
} else {
    quizQuestionAndAnswerCard(for: q, key: qKey)
    quizSubmitControl
}
#else
quizQuestionAndAnswerCard(for: q, key: qKey)
quizSubmitControl
#endif

                } else {

                ScrollView {

                    VStack(spacing: 16) {

                        if engagement {
                            let scorePct = vm.results.isEmpty ? 0 :
                            Double(vm.results.filter(\.isCorrect).count) / Double(vm.results.count)

                            ZStack {
                                Circle()
                                    .stroke(
                                        .tertiary,
                                        style: differentiateWithoutColor
                                            ? StrokeStyle(lineWidth: 4, lineCap: .butt, dash: [2, 6])
                                            : StrokeStyle(lineWidth: 14)
                                    )

                                Circle()
                                    .trim(from: 0, to: scorePct)
                                    .stroke(
                                        AngularGradient(
                                            colors: [.accentColor, .green],
                                            center: .center
                                        ),
                                        style: StrokeStyle(lineWidth: 14, lineCap: .round)
                                    )
                                    .rotationEffect(.degrees(-90))
                                    .animation(.spring(response: 1.0, dampingFraction: 0.8), value: scorePct)

                                if differentiateWithoutColor && scorePct > 0 {
                                    Circle()
                                        .trim(from: max(scorePct - 0.01, 0), to: scorePct)
                                        .stroke(Color.primary, style: StrokeStyle(lineWidth: 14, lineCap: .butt))
                                        .rotationEffect(.degrees(-90))
                                        .animation(.spring(response: 1.0, dampingFraction: 0.8), value: scorePct)
                                }

                                if #available(iOS 16.0, *) {
                                    Text("\(Int(scorePct * 100))%")
                                        .font(.system(size: 34, weight: .bold, design: .rounded))
                                        .contentTransition(.numericText())
                                } else {
                                    Text("\(Int(scorePct * 100))%")
                                        .font(.system(size: 34, weight: .bold, design: .rounded))
                                }
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Score")
                            .accessibilityValue("\(Int(scorePct * 100)) percent")
                            .frame(width: 140, height: 140)
                            .padding(.top, 8)
                        }

                        Text(simpleMode ? "Great Job! 🎉" : (vm.quizFinished ? "Your Results" : "Done!"))
                            .font(simpleMode ? .system(size: 40, weight: .bold, design: .rounded) : .largeTitle.bold())

                        let missed = vm.results.filter { !$0.isCorrect }

                        if !missed.isEmpty {
                            Group {
                                if engagement {
                                    Button("Redo Missed (\(missed.count))") {
                                        vm.startRetry(of: missed.map(\.question))
                                    }
                                    .buttonStyle(PulseSubmitStyle())
                                } else {
                                    Button("Redo Missed (\(missed.count))") {
                                        vm.startRetry(of: missed.map(\.question))
                                    }
                                    .buttonStyle(.borderedProminent)
                                }
                            }
                            .padding(.bottom, 8)

                            teachMeButton
                        }

                        ForEach(Array(vm.results.enumerated()), id: \.element.id) { index, r in
                            VStack(alignment: .leading, spacing: simpleMode ? 8 : 4) {
                                if simpleMode {
                                    HStack {
                                        Image(systemName: r.isCorrect ? "star.fill" : "arrow.counterclockwise.circle.fill")
                                            .foregroundStyle(r.isCorrect ? .yellow : .orange)
                                            .font(.title2)
                                        Text(r.question)
                                            .font(.system(size: 20, weight: .semibold, design: .rounded))
                                    }
                                    if !r.isCorrect {
                                        Text("Answer: \(r.correctAnswers.joined(separator: ", "))")
                                            .font(.system(size: 18, design: .rounded))
                                            .foregroundStyle(.secondary)
                                    }
                                } else {
                                    Text(r.question).bold()

                                    HStack(spacing: 6) {
                                        if differentiateWithoutColor {
                                            Image(systemName: r.isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                                        }
                                        Text("You: \(r.userAnswer)")
                                    }
                                    .foregroundStyle(r.isCorrect ? .green : .red)
                                    .accessibilityElement(children: .combine)
                                    .accessibilityLabel("Your answer: \(r.userAnswer), \(r.isCorrect ? "correct" : "incorrect")")

                                    Text("Correct: \(r.correctAnswers.joined(separator: ", "))")
                                }
                            }
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 14)
                                    .fill(.thinMaterial)
                            )
                            .padding(.horizontal, engagement ? 16 : 0)
                            .opacity(engagement ? (optionsAppeared ? 1 : 0) : 1)
                            .offset(y: engagement ? (optionsAppeared ? 0 : 10) : 0)
                            .animation(
                                engagement
                                ? .spring(response: 0.4, dampingFraction: 0.8).delay(Double(index) * 0.05)
                                : .default,
                                value: optionsAppeared
                            )
                        }
                    }
                }
                .onAppear {
                    optionsAppeared = false
                    withAnimation { optionsAppeared = true }
                }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .modifier(QuizKeyHandler(focus: $focus) { isReturn, chars, mods in
            handleQuizKey(isReturn: isReturn, chars: chars, modifiers: mods)
        })
        .background {
            if libraryBackgroundActive && quizLibraryBackground {
                LibraryBackgroundView().ignoresSafeArea()
            }
        }
        .onChange(of: vm.currentIndex) { newIndex in
            guard vm.resultsPerGroup, vm.hasGroups, !vm.cramMode,
                  newIndex > 0, newIndex < vm.questions.count else { return }

            let prev = newIndex - 1
            guard vm.groupName(of: vm.questions[prev].1)
                    != vm.groupName(of: vm.questions[newIndex].1) else { return }

            groupRecap = makeGroupRecap(finishedIndex: prev)
        }
        // CHANGED: restore keyboard focus when the recap sheet goes away
        .sheet(item: $groupRecap, onDismiss: {
            restoreQuizFocus()
        }) { recap in
            GroupRecapView(recap: recap) { groupRecap = nil }
                .interactiveDismissDisabled()
        }
    }

    // NEW: put this right after quizBody
    private func restoreQuizFocus() {
        guard vm.currentIndex < vm.questions.count else { return }
        let q = vm.questions[vm.currentIndex].1
        let target: QuizFocus = isTextType(q.type) ? .answer : .quiz

        // Clear first so SwiftUI sees a real change even if the value is the same
        focus = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            focus = target
        }
    }
    
    
    @ViewBuilder
    var quiz: some View {
        Group {
            if !vm.quizStarted {
                quizStartScreen
            } else {
                quizBody
            }
        }
        .sheet(isPresented: $showHTMLPreview) {
            if #available(iOS 16.0, *) {
                NavigationStack {
                    HTMLCodePreview(html: vm.userAnswer)
                        .navigationTitle("Preview")
                        .toolbar {
                            ToolbarItem(placement: .navigationBarTrailing) {
                                Button("Done") {
                                    showHTMLPreview = false
                                }
                            }
                        }
                }
            } else {
                NavigationView {
                    HTMLCodePreview(html: vm.userAnswer)
                        .navigationTitle("Preview")
                        .toolbar {
                            ToolbarItem(placement: .navigationBarTrailing) {
                                Button("Done") {
                                    showHTMLPreview = false
                                }
                            }
                        }
                }
                .navigationViewStyle(.stack)
            }
        }
        .sheet(isPresented: $showTeachMe) {
            teachMeSheet
        }
    
    }
    

    
    // MARK: Results kept (unchanged)
    
    var results: some View {
        
    
        
         ScrollView {
            VStack(spacing: 12) {
                Text("Results")
                    .font(.largeTitle.bold())
                
                ForEach(vm.results) { r in
                    VStack(alignment: .leading) {
                        Text(r.question)
                            .bold()
                        
                        Text("You: \(r.userAnswer)")
                            .foregroundStyle(r.isCorrect ? .green : .red)
                        
                        if !r.type.contains("explain") {
                            Text("Correct: \(r.correctAnswers.joined(separator: ", "))")
                        }
                    }
                    .padding()
                }
            }
            .padding()
        }
    }
    
    
    // MARK: - Engagement Helpers
    
    struct AnyButtonStyle: ButtonStyle {
        private let _makeBody: (Configuration) -> AnyView
        init<S: ButtonStyle>(_ style: S) {
            _makeBody = { config in AnyView(style.makeBody(configuration: config)) }
        }
        func makeBody(configuration: Configuration) -> some View {
            _makeBody(configuration)
        }
    }
    
    struct PulseSubmitStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            Group {
                if #available(iOS 26.0, *) {
                    configuration.label
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                        .foregroundStyle(.white)
                        .background {
                            Capsule()
                                .fill(.clear)
                                .glassEffect(
                                    .regular
                                        .tint(.accentColor)
                                        .interactive()
                                )
                        }
                } else {
                    configuration.label
                        .padding(.horizontal, 24)
                        .padding(.vertical, 12)
                        .background(
                            Capsule().fill(
                                LinearGradient(
                                    colors: [
                                        .accentColor,
                                        .accentColor.opacity(0.75)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        )
                        .foregroundStyle(.white)
                }
            }
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .shadow(
                color: .accentColor.opacity(0.4),
                radius: configuration.isPressed ? 2 : 8,
                y: 4
            )
            .animation(
                .spring(response: 0.3, dampingFraction: 0.6),
                value: configuration.isPressed
            )
        }
    }
    
    struct CorrectBurstView: View {
        @State private var animate = false
        private let particleCount = 10
        
        var body: some View {
            ZStack {
                ForEach(0..<particleCount, id: \.self) { i in
                    let angle = Double(i) / Double(particleCount) * 2 * .pi
                    Circle()
                        .fill([Color.yellow, .green, .accentColor, .orange].randomElement()!)
                        .frame(width: 6, height: 6)
                        .offset(
                            x: animate ? cos(angle) * 50 : 0,
                            y: animate ? sin(angle) * 50 : 0
                        )
                        .opacity(animate ? 0 : 1)
                }
            }
            .onAppear {
                withAnimation(.easeOut(duration: 0.6)) {
                    animate = true
                }
            }
        }
    }
    
    
    
    
    enum QuizFocus: Hashable { case quiz, answer }

    struct QuizKeyHandler: ViewModifier {
        var focus: FocusState<QuizFocus?>.Binding
        var handler: (_ isReturn: Bool, _ chars: String, _ modifiers: EventModifiers) -> Bool

        func body(content: Content) -> some View {
            if #available(iOS 17.0, *) {
                content
                    .focusable()
                    .focused(focus, equals: .quiz)
                    .focusEffectDisabled()
                    .onKeyPress(phases: .down) { press in
                        handler(press.key == .return, press.characters, press.modifiers)
                            ? .handled : .ignored
                    }
            } else {
                content
            }
        }
    }

    struct ReturnSubmit: ViewModifier {
        enum Mode { case plain, command }
        let mode: Mode
        let action: () -> Void

        func body(content: Content) -> some View {
            if #available(iOS 17.0, *) {
                content.onKeyPress(.return, phases: .down) { press in
                    switch mode {
                    case .plain:
                        if press.modifiers.contains(.shift) { return .ignored } // newline
                        action(); return .handled
                    case .command:
                        if press.modifiers.contains(.command) { action(); return .handled }
                        return .ignored
                    }
                }
            } else {
                content
            }
        }
    }
    
    
    
    #Preview {
        ContentView()
    }
}
