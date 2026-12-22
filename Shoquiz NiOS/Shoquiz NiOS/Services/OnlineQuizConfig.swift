//
//  OnlineQuizConfig.swift
//  Shoquiz NiOS
//
//  Created by kat on 11/29/26.
//


import Combine
import SwiftUI

enum OnlineQuizConfig {
    static let folderURL = URL(string: "https://shoquiz.vercel.app/quizzes/")!
    static var indexURL: URL { folderURL.appendingPathComponent("index.json") }
    static let sharedIndexesURL = URL(string: "https://shoquiz.vercel.app/api/quiz-index/")!
}

enum OnlineQuizColor {
    static let names = ["red", "orange", "yellow", "green", "mint", "teal",
                        "cyan", "blue", "indigo", "purple", "pink", "brown"]

    static func color(_ name: String) -> Color {
        switch name.lowercased() {
        case "red": return .red
        case "orange": return .orange
        case "yellow": return .yellow
        case "green": return .green
        case "mint": return .mint
        case "teal": return .teal
        case "cyan": return .cyan
        case "indigo": return .indigo
        case "purple": return .purple
        case "pink": return .pink
        case "brown": return .brown
        default: return .blue
        }
    }

    @ViewBuilder
    static func symbolImage(_ name: String) -> some View {
        if UIImage(systemName: name) != nil { Image(systemName: name) }
        else { Image(name) }
    }
}

struct OnlineQuiz: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let file: String
    let color: String
    let color2: String?
    let symbol: String
    let category: String?
    var sourceName: String? = nil

    var downloadURL: URL? {
        if file.lowercased().hasPrefix("http") { return URL(string: file) }
        return URL(string: file, relativeTo: OnlineQuizConfig.folderURL)?.absoluteURL
    }
    var safeID: String { id.replacingOccurrences(of: "/", with: "-") }

    func groupedBySource(_ name: String) -> OnlineQuiz {
        OnlineQuiz(id: id, title: title, file: file, color: color,
                   color2: color2, symbol: symbol, category: category, sourceName: name)
    }
}

struct OnlineQuizIndex: Codable { let quizzes: [OnlineQuiz] }

private struct SharedQuizIndex: Codable {
    var quizzes: [OnlineQuiz]
}

private struct SharedIndexRequest: Codable {
    var secret: String
    var index: SharedQuizIndex
}

private struct SharedIndexResponse: Codable {
    var index: SharedQuizIndex
}

private enum OnlineQuizSortMode: String, CaseIterable, Identifiable {
    case category, source
    var id: String { rawValue }
    var title: String { self == .category ? "Category" : "Quiz Source" }
}

private enum OnlineQuizShareError: Error {
    case invalidCodeWord, notFound, uploadFailed, invalidQuiz, unavailable
}

private enum QuizCodeWord {
    // The code word is public, so keep it short, readable, and safe for a URL.
    private static let blocked = Set([
        "fuck", "shit", "bitch", "asshole", "bastard", "cunt", "dick", "pussy",
        "nigger", "nigga", "faggot", "retard", "porn", "nude", "nudes", "nudity", "naked",
        "nsfw", "hentai", "sex", "xxx", "rape", "whore", "slut", "kike", "chink", "spic", "gook",
        "coon", "dyke", "tranny", "wetback", "raghead", "towelhead","pemberton"
    ])

    static func normalized(_ value: String) -> String? {
        let word = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard (3...24).contains(word.count),
              word.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") })
        else { return nil }
        let parts = word.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        guard !parts.contains(where: { blocked.contains(String($0)) }),
              !blocked.contains(where: { word.contains($0) }) else { return nil }
        return word
    }
}

@MainActor
final class OnlineQuizStore: ObservableObject {
    @Published var quizzes: [OnlineQuiz] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var busy: Set<String> = []
    @Published var present: Set<String> = []   // already in the library (file exists)
    @Published var sharedQuizzes: [OnlineQuiz] = []

    func fileURL(_ q: OnlineQuiz) -> URL {
        ShoquizViewModel.docs.appendingPathComponent("\(q.safeID).shoquizn")
    }

    func recomputePresent() {
        present = Set((quizzes + sharedQuizzes)
            .filter { FileManager.default.fileExists(atPath: fileURL($0).path) }
            .map { $0.id })
    }

    func refresh() async {
        isLoading = true
        errorMessage = nil
        do {
            var req = URLRequest(url: OnlineQuizConfig.indexURL)
            req.cachePolicy = .reloadIgnoringLocalCacheData
            let (data, _) = try await URLSession.shared.data(for: req)
            quizzes = try JSONDecoder().decode(OnlineQuizIndex.self, from: data).quizzes
            recomputePresent()
        } catch {
            errorMessage = "Couldn't load quizzes. Check your connection and try again."
        }
        isLoading = false
    }

    func loadShared(codeWord: String) async throws -> [OnlineQuiz] {
        guard let word = QuizCodeWord.normalized(codeWord),
              let url = URL(string: word, relativeTo: OnlineQuizConfig.sharedIndexesURL)?.absoluteURL
        else { throw OnlineQuizShareError.invalidCodeWord }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw OnlineQuizShareError.notFound
        }
        let index = try JSONDecoder().decode(SharedIndexResponse.self, from: data).index
        return index.quizzes.map { $0.groupedBySource(word) }
    }

    func appendShared(_ quizzes: [OnlineQuiz]) {
        var known = Set(sharedQuizzes.map(\.id))
        sharedQuizzes.append(contentsOf: quizzes.filter { known.insert($0.id).inserted })
        recomputePresent()
    }

    func add(_ quiz: OnlineQuiz, applyStyle: (URL, OnlineQuiz) -> Void) async -> Bool {
        guard let url = quiz.downloadURL else { return false }
        busy.insert(quiz.id)
        defer { busy.remove(quiz.id) }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let resolvedData = try await resolvingQuestionFormats(in: data)
            let decoded = try JSONDecoder().decode(ShoquizData.self, from: resolvedData)
            let availableFormats = Set(decoded.customQuestionFormats?.map(\.id) ?? [])
            let requiredFormats = Set(decoded.questions.values.compactMap(\.customFormatID))
            guard requiredFormats.isSubset(of: availableFormats) else {
                throw OnlineQuizShareError.invalidQuiz
            }

            let dest = fileURL(quiz)
            try resolvedData.write(to: dest, options: .atomic)
            applyStyle(dest, quiz)
            present.insert(quiz.id)
            return true
        } catch {
            errorMessage = "Couldn't add \"\(quiz.title)\"."
            return false
        }
    }

    private func resolvingQuestionFormats(in data: Data) async throws -> Data {
        guard var root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let formatFiles = root["customQuestionFormatFiles"] as? [String: String] else {
            return data
        }

        var formats = root["customQuestionFormats"] as? [[String: Any]] ?? []
        let existingIDs = Set(formats.compactMap { $0["id"] as? String })
        let missingFiles = formatFiles.filter { !existingIDs.contains($0.key) }
        guard !missingFiles.isEmpty else { return data }

        for (id, rawURL) in missingFiles {
            guard let url = URL(string: rawURL),
                  url.scheme == "https",
                  url.host == "files.catbox.moe" else {
                throw OnlineQuizShareError.invalidQuiz
            }
            let (formatData, response) = try await URLSession.shared.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                throw OnlineQuizShareError.invalidQuiz
            }
            let format = try JSONDecoder().decode(CustomQuestionFormat.self, from: formatData)
            guard format.id == id else { throw OnlineQuizShareError.invalidQuiz }
            let encodedFormat = try JSONEncoder().encode(format)
            let formatObject = try JSONSerialization.jsonObject(with: encodedFormat)
            formats.append(formatObject as? [String: Any] ?? [:])
        }

        root["customQuestionFormats"] = formats
        return try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
    }
}

struct OnlineQuizzesView: View {
    let applyStyle: (URL, OnlineQuiz) -> Void
    let onAdded: () -> Void

    @StateObject private var store = OnlineQuizStore()
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var selectedCategory: String? = nil   // nil = all
    @State private var showShareQuizzes = false
    @State private var showEnterCodeWord = false
    @State private var codeWord = ""
    @AppStorage("shoquiz.myQuizIndexCodeWord") private var myQuizIndexCodeWord = ""
    @AppStorage("shoquiz.addedOnlineQuizCodeWords") private var addedCodeWordsJSON = "[]"
    @State private var addedCodeWords: [String] = []
    @State private var sortMode: OnlineQuizSortMode = .category
    @State private var codeWordError: String?
    @State private var isResolvingCodeWord = false

    private static let uncategorized = "Other"

    private struct CategorySection: Identifiable {
        let name: String
        let quizzes: [OnlineQuiz]
        var id: String { name }
    }

    private func categoryName(_ q: OnlineQuiz) -> String {
        let c = (q.category ?? "").trimmingCharacters(in: .whitespaces)
        return c.isEmpty ? Self.uncategorized : c
    }

    private var categories: [String] {
        Set((store.quizzes + store.sharedQuizzes).map { categoryName($0) }).sorted { a, b in
            if a == Self.uncategorized { return false }   // "Other" always last
            if b == Self.uncategorized { return true }
            return a.localizedCaseInsensitiveCompare(b) == .orderedAscending
        }
    }

    private func sourceName(_ quiz: OnlineQuiz) -> String {
        let source = (quiz.sourceName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return source.isEmpty ? "Shoquiz" : source
    }

    private var groupNames: [String] {
        let all = store.quizzes + store.sharedQuizzes
        let names = sortMode == .category
            ? all.map { categoryName($0) }
            : all.map { sourceName($0) }
        return Array(Set(names)).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    private var filteredQuizzes: [OnlineQuiz] {
        let q = searchText.trimmingCharacters(in: .whitespaces)
        return (store.quizzes + store.sharedQuizzes).filter { quiz in
            (selectedCategory == nil || categoryName(quiz) == selectedCategory)
            && (q.isEmpty || quiz.title.localizedCaseInsensitiveContains(q))
        }
    }

    private var sections: [CategorySection] {
        groupNames.compactMap { name in
            let items = filteredQuizzes.filter { quiz in
                sortMode == .category ? categoryName(quiz) == name : sourceName(quiz) == name
            }
            return items.isEmpty ? nil : CategorySection(name: name, quizzes: items)
        }
    }

    var body: some View {
        Group {
            if #available(iOS 16.0, *) {
                NavigationStack { screen }
            } else {
                NavigationView { screen }
                    .navigationViewStyle(.stack)
            }
        }
        .task {
            await store.refresh()
            await loadSavedCodeWords()
        }
        .sheet(isPresented: $showShareQuizzes) { QuizIndexSharingView() }
        .alert("Enter a code word", isPresented: $showEnterCodeWord) {
            TextField("Code word", text: $codeWord)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Cancel", role: .cancel) { codeWordError = nil }
            Button("Find Quizzes") { Task { await resolveCodeWord() } }
        } message: {
            Text(codeWordError ?? "Type the code word the quiz creator gave you.")
        }
        .alert("Couldn't Find Quizzes", isPresented: Binding(
            get: { codeWordError != nil && !showEnterCodeWord },
            set: { if !$0 { codeWordError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: { Text(codeWordError ?? "Try again.") }
    }

    private var screen: some View {
        onlineContent
            .navigationTitle("Online Quizzes")
            .searchable(text: $searchText, prompt: "Search quizzes")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    closeButton
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button { showEnterCodeWord = true } label: { Label("Enter a code word", systemImage: "key") }
                        Button { showShareQuizzes = true } label: {
                            Label(myQuizIndexCodeWord.isEmpty ? "How do I share?" : "My Quiz Index",
                                  systemImage: myQuizIndexCodeWord.isEmpty ? "square.and.arrow.up" : "list.bullet.rectangle")
                        }
                        Picker("Group by", selection: $sortMode) {
                            ForEach(OnlineQuizSortMode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        if categories.count > 1 { categoryMenu }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
            .alert(
                "Couldn't Add Quiz",
                isPresented: Binding(
                    get: { store.errorMessage != nil && (!store.quizzes.isEmpty || !store.sharedQuizzes.isEmpty) },
                    set: { if !$0 { store.errorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(store.errorMessage ?? "Unknown error.")
            }
    }

    @MainActor
    private func resolveCodeWord() async {
        isResolvingCodeWord = true
        defer { isResolvingCodeWord = false }
        do {
            guard let word = QuizCodeWord.normalized(codeWord) else { throw OnlineQuizShareError.invalidCodeWord }
            let quizzes = try await store.loadShared(codeWord: word)
            store.appendShared(quizzes)
            if !addedCodeWords.contains(word) {
                addedCodeWords.append(word)
                if let data = try? JSONEncoder().encode(addedCodeWords),
                   let json = String(data: data, encoding: .utf8) {
                    addedCodeWordsJSON = json
                }
            }
            if quizzes.isEmpty {
                codeWordError = "That index doesn't have any quizzes yet."
            }
        } catch {
            codeWordError = "No index was found for that code word. Check the spelling and try again."
        }
    }

    @MainActor
    private func loadSavedCodeWords() async {
        guard let data = addedCodeWordsJSON.data(using: .utf8),
              let words = try? JSONDecoder().decode([String].self, from: data) else { return }
        addedCodeWords = words.compactMap(QuizCodeWord.normalized)
        for word in addedCodeWords {
            if let quizzes = try? await store.loadShared(codeWord: word) {
                store.appendShared(quizzes)
            }
        }
    }

    private var categoryMenu: some View {
        Menu {
            Picker("Category", selection: $selectedCategory) {
                Text("All").tag(String?.none)
                ForEach(categories, id: \.self) { name in
                    Text(name).tag(String?.some(name))
                }
            }
        } label: {
            Image(systemName: selectedCategory == nil
                  ? "line.3.horizontal.decrease.circle"
                  : "line.3.horizontal.decrease.circle.fill")
        }
    }

    @ViewBuilder
    private var onlineContent: some View {
        if store.isLoading && store.quizzes.isEmpty {
            ProgressView("Loading quizzes…")
        } else if store.quizzes.isEmpty && store.sharedQuizzes.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "wifi.slash").font(.largeTitle)
                Text(store.errorMessage ?? "No quizzes yet.")
                    .multilineTextAlignment(.center)
                Button("Try Again") { Task { await store.refresh() } }
            }
            .padding()
        } else {
            List {
                ForEach(sections) { section in
                    Section {
                        ForEach(section.quizzes) { quiz in
                            row(for: quiz)
                        }
                    } header: {
                        if groupNames.count > 1 {
                            Text(section.name)
                        }
                    }
                }
            }
        }
    }

    private func row(for quiz: OnlineQuiz) -> some View {
        let isAdded = store.present.contains(quiz.id)
        let isBusy = store.busy.contains(quiz.id)

        return Button {
            Task { if await store.add(quiz, applyStyle: applyStyle) { onAdded() } }
        } label: {
            HStack(spacing: 16) {
                RoundedRectangle(cornerRadius: 16)
                    .fill(OnlineQuizColor.color(quiz.color))
                    .frame(width: 50, height: 50)
                    .overlay {
                        OnlineQuizColor.symbolImage(quiz.symbol)
                            .font(.title3)
                            .foregroundStyle(.white)
                    }

                Text(quiz.title)
                    .font(.headline)
                    .foregroundStyle(.primary)

                Spacer()

                if isBusy {
                    ProgressView()
                } else if isAdded {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else {
                    Image(systemName: "plus.circle.fill")
                        .foregroundStyle(Color.accentColor)
                }
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isAdded || isBusy)
    }

    private var closeButton: some View {
        Button {
            dismiss()
        } label: {
            if #available(iOS 16.0, *) {
                Label("Close", systemImage: "xmark")
            } else {
                Image(systemName: "xmark")
                    .accessibilityLabel("Close")
            }
        }
    }
}

// MARK: - Personal index editor and Catbox publishing

private struct QuizIndexDraft: Identifiable, Codable, Equatable {
    var id: String
    var fileURL: URL?
    var remoteQuiz: OnlineQuiz?
    var title: String
    var category: String
    var color: String
    var color2: String
    var symbol: String

    init(file: URL) {
        id = "local:" + file.lastPathComponent
        fileURL = file
        remoteQuiz = nil
        title = file.deletingPathExtension().lastPathComponent
        category = ""
        color = "blue"
        color2 = "teal"
        symbol = "book.fill"
    }

    init(quiz: OnlineQuiz) {
        id = "remote:" + quiz.id
        fileURL = nil
        remoteQuiz = quiz
        title = quiz.title
        category = quiz.category ?? ""
        color = quiz.color
        color2 = quiz.color2 ?? "teal"
        symbol = quiz.symbol
    }
}

private struct QuizIndexSharingView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var membership = StoreManager.shared
    @AppStorage("debugMeEverything") private var debugMeEverything = false
    @AppStorage("debugFakeMembership") private var debugFakeMembership = false
    @AppStorage("shoquiz.myQuizIndexCodeWord") private var savedCodeWord = ""
    @AppStorage("shoquiz.myQuizIndexDraftCodeWord") private var persistedDraftCodeWord = ""
    @AppStorage("shoquiz.myQuizIndexCodeWordChangedAt") private var codeWordChangedAt = 0.0
    @State private var codeWord = ""
    @State private var drafts: [QuizIndexDraft] = []
    @State private var availableFiles: [URL] = []
    @State private var showAddQuiz = false
    @State private var isWorking = false
    @State private var isLoadingIndex = false
    @State private var message: String?
    @State private var messageIsError = false
    @State private var uploadedCodeWord: String?

    private let secretsKey = "shoquiz.sharedIndexSecrets"
    private let cacheKey = "shoquiz.sharedIndexCache"
    private var isEffectivelyPlus: Bool {
        #if targetEnvironment(macCatalyst)
        return true
        #else
        if #available(iOS 16.0, *) {
            return membership.isPlus || debugFakeMembership || TrialManager.shared.isTrialActive
        } else {
            return true
        }
        #endif
    }
    private var uploadLimit: Int {
        if ShoquizBuildMode.isSideStore { return 2 }
        return debugMeEverything ? 999 : (isEffectivelyPlus ? 48 : 2)
    }
    private var hasDME: Bool { debugMeEverything }
    private var nextCodeWordChangeDate: Date? {
        guard !savedCodeWord.isEmpty else { return nil }
        let changedAt = codeWordChangedAt > 0 ? Date(timeIntervalSince1970: codeWordChangedAt) : Date()
        return Calendar.current.date(byAdding: .year, value: 1, to: changedAt)
    }
    private var canChangeCodeWord: Bool {
        guard !savedCodeWord.isEmpty else { return true }
        return nextCodeWordChangeDate.map { Date() >= $0 } ?? false
    }

    var body: some View {
        NavigationView {
            List {
                Section {
                    TextField("Code word", text: $codeWord)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(!canChangeCodeWord)
                        .onChange(of: codeWord) { _ in
                            persistedDraftCodeWord = codeWord
                            uploadedCodeWord = nil
                            message = nil
                            persistDrafts()
                            Task { await loadOwnedIndex() }
                        }
                    Text("Friends type this word in Online Quizzes to find your index.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Your code word")
                } footer: {
                    if let nextCodeWordChangeDate, !canChangeCodeWord {
                        Text("Code words can be changed once a year. Your next change is available \(DateFormatter.localizedString(from: nextCodeWordChangeDate, dateStyle: .medium, timeStyle: .none)).")
                    } else {
                        Text("Use 3–24 letters or numbers. Code words are public and should be shared only with people you trust.")
                    }
                }

                Section {
                    if drafts.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "list.bullet.rectangle").font(.largeTitle).foregroundStyle(.secondary)
                            Text("Your index is empty").font(.headline)
                            Text("Add a quiz from your library to get started.").font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                        .listRowBackground(Color.clear)
                    } else {
                        ForEach(drafts) { draft in
                            NavigationLink(destination: QuizIndexDraftEditor(draft: binding(for: draft.id))) {
                                draftRow(draft)
                            }
                        }
                        .onMove { drafts.move(fromOffsets: $0, toOffset: $1) }
                        .onDelete { drafts.remove(atOffsets: $0) }
                    }
                } header: {
                    HStack {
                        Text("Quizzes")
                        Spacer()
                        Text("\(drafts.count) of \(uploadLimit)")
                            .foregroundStyle(.secondary)
                    }
                } footer: {
                    Text(ShoquizBuildMode.isSideStore
                         ? "Quiz indexes in this build can contain up to 2 quizzes."
                         : hasDME
                            ? "You have DME and can publish up to 999 quizzes. Nice!"
                            : isEffectivelyPlus
                                ? "Shoquiz+ lets you publish up to 48 quizzes."
                                : "Free accounts can publish 2 quizzes. Shoquiz+ can publish 48.")
                }

                if let uploadedCodeWord {
                    Section("Published") {
                        Label("Your index is live", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text("Share the code word: \(uploadedCodeWord)")
                            .font(.headline)
                            .textSelection(.enabled)
                    }
                }

                if let message {
                    Section {
                        Label(message, systemImage: messageIsError ? "exclamationmark.triangle.fill" : "info.circle")
                            .foregroundStyle(messageIsError ? .red : .secondary)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(savedCodeWord.isEmpty ? "How do I share?" : "My Quiz Index")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack {
                        EditButton()
                        Button { showAddQuiz = true } label: {
                            Image(systemName: "plus")
                        }
                        .disabled(drafts.count >= uploadLimit || availableFiles.isEmpty)
                        .accessibilityLabel("Add a quiz to your index")
                    }
                }
                ToolbarItem(placement: .bottomBar) {
                    Button {
                        Task { await publish() }
                    } label: {
                        HStack {
                            Spacer()
                            if isWorking || isLoadingIndex { ProgressView().padding(.trailing, 6) }
                            Text(isWorking ? "Uploading…" : "Upload and Save Index")
                            Spacer()
                        }
                    }
                    .disabled(isWorking || isLoadingIndex || drafts.isEmpty || drafts.count > uploadLimit)
                }
            }
            .sheet(isPresented: $showAddQuiz) {
                addQuizSheet
            }
            .onChange(of: drafts) { _ in persistDrafts() }
            .onAppear {
                loadFiles()
                if !savedCodeWord.isEmpty && codeWordChangedAt == 0 {
                    codeWordChangedAt = Date().timeIntervalSince1970
                }
                if codeWord.isEmpty {
                    if !savedCodeWord.isEmpty {
                        codeWord = canChangeCodeWord && !persistedDraftCodeWord.isEmpty
                            ? persistedDraftCodeWord : savedCodeWord
                    } else if !persistedDraftCodeWord.isEmpty {
                        codeWord = persistedDraftCodeWord
                    } else if let oldSecrets = UserDefaults.standard.dictionary(forKey: secretsKey) as? [String: String],
                              oldSecrets.count == 1, let oldCodeWord = oldSecrets.keys.first {
                        savedCodeWord = oldCodeWord
                        codeWordChangedAt = Date().timeIntervalSince1970
                        codeWord = oldCodeWord
                    }
                }
                Task { await loadOwnedIndex() }
            }
        }
    }

    private func binding(for id: String) -> Binding<QuizIndexDraft> {
        Binding(
            get: { drafts.first(where: { $0.id == id }) ?? QuizIndexDraft(file: ShoquizViewModel.docs) },
            set: { updated in
                guard let index = drafts.firstIndex(where: { $0.id == id }) else { return }
                drafts[index] = updated
            }
        )
    }

    private func draftRow(_ draft: QuizIndexDraft) -> some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 12)
                .fill(LinearGradient(
                    colors: isEffectivelyPlus
                        ? [OnlineQuizColor.color(draft.color), OnlineQuizColor.color(draft.color2)]
                        : [OnlineQuizColor.color(draft.color)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                .frame(width: 46, height: 46)
                .overlay {
                    OnlineQuizColor.symbolImage(draft.symbol)
                        .font(.headline)
                        .foregroundStyle(.white)
                }
            VStack(alignment: .leading, spacing: 3) {
                Text(draft.title).font(.headline).lineLimit(1)
                Text(draft.category.isEmpty ? (draft.fileURL == nil ? "Uploaded quiz" : "From your library") : draft.category)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 3)
    }

    private var addQuizSheet: some View {
        NavigationView {
            List {
                ForEach(availableFiles.filter { file in
                    !drafts.contains(where: { $0.fileURL?.lastPathComponent == file.lastPathComponent })
                }, id: \.path) { file in
                    Button {
                        addLocalQuiz(file)
                        showAddQuiz = false
                    } label: {
                        Label(file.deletingPathExtension().lastPathComponent, systemImage: "doc.text")
                            .foregroundStyle(.primary)
                    }
                }
            }
            .navigationTitle("Add a Quiz")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { showAddQuiz = false }
                }
            }
        }
    }

    private func addLocalQuiz(_ file: URL) {
        let word = QuizCodeWord.normalized(codeWord) ?? codeWord.lowercased()
        let expectedID = "\(word)_\(file.deletingPathExtension().lastPathComponent)"
        if let existing = drafts.firstIndex(where: { $0.remoteQuiz?.id == expectedID }) {
            drafts[existing].fileURL = file
            return
        }
        drafts.append(QuizIndexDraft(file: file))
    }

    private func loadFiles() {
        let docs = ShoquizViewModel.docs
        availableFiles = ((try? FileManager.default.contentsOfDirectory(
            at: docs, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
        )) ?? [])
            .filter { $0.pathExtension.lowercased() == "shoquizn" }
            .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
    }

    @MainActor
    private func loadOwnedIndex() async {
        let word = QuizCodeWord.normalized(codeWord) ?? ""
        guard !word.isEmpty else { return }

        let cache = UserDefaults.standard.dictionary(forKey: cacheKey) as? [String: Data] ?? [:]
        var hasCachedDrafts = false
        if let data = cache[word], QuizCodeWord.normalized(codeWord) == word {
            if let savedDrafts = try? JSONDecoder().decode([QuizIndexDraft].self, from: data) {
                drafts = savedDrafts
                hasCachedDrafts = true
            } else if let savedQuizzes = try? JSONDecoder().decode([OnlineQuiz].self, from: data) {
                drafts = savedQuizzes.map { QuizIndexDraft(quiz: $0) }
                hasCachedDrafts = true
            }
        }

        let secrets = UserDefaults.standard.dictionary(forKey: secretsKey) as? [String: String] ?? [:]
        guard secrets[word] != nil, !hasCachedDrafts else { return }
        isLoadingIndex = true
        defer { isLoadingIndex = false }
        do {
            let url = OnlineQuizConfig.sharedIndexesURL.appendingPathComponent(word)
            var request = URLRequest(url: url)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  QuizCodeWord.normalized(codeWord) == word else { return }
            let quizzes = try JSONDecoder().decode(SharedIndexResponse.self, from: data).index.quizzes
            drafts = quizzes.map { QuizIndexDraft(quiz: $0) }
            var updatedCache = cache
            updatedCache[word] = try JSONEncoder().encode(drafts)
            UserDefaults.standard.set(updatedCache, forKey: cacheKey)
        } catch {
            message = "Couldn't refresh your saved index. Your saved copy is still available."
            messageIsError = true
        }
    }

    @MainActor
    private func publish() async {
        message = nil
        guard let word = QuizCodeWord.normalized(codeWord) else {
            message = "Choose a 3–24 character code word without profanity, slurs, or sexual terms."
            messageIsError = true
            return
        }
        guard savedCodeWord.isEmpty || savedCodeWord == word || canChangeCodeWord else {
            message = "You can change your code word once a year. Try again after the date shown above."
            messageIsError = true
            return
        }
        guard !drafts.isEmpty, drafts.count <= uploadLimit else {
            message = "Select between 1 and \(uploadLimit) quizzes."
            messageIsError = true
            return
        }

        isWorking = true
        defer { isWorking = false }
        do {
            let previousCodeWord = savedCodeWord
            var indexQuizzes: [OnlineQuiz] = []
            for draft in drafts {
                let remoteFile: String
                let quizID: String
                if let file = draft.fileURL {
                    let data = try Data(contentsOf: file)
                    _ = try JSONDecoder().decode(ShoquizData.self, from: data)
                    let shareData = try await quizDataWithUploadedFormats(data, indexWord: word)
                    let remoteURL = try await uploadToCatbox(shareData, filename: file.lastPathComponent)
                    remoteFile = remoteURL.absoluteString
                    quizID = draft.remoteQuiz?.id ?? "\(word)_\(file.deletingPathExtension().lastPathComponent)"
                } else if let remote = draft.remoteQuiz {
                    remoteFile = remote.file
                    quizID = remote.id
                } else {
                    continue
                }

                let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !title.isEmpty else { throw OnlineQuizShareError.invalidQuiz }
                let category = draft.category.trimmingCharacters(in: .whitespacesAndNewlines)
                indexQuizzes.append(OnlineQuiz(
                    id: quizID,
                    title: title,
                    file: remoteFile,
                    color: draft.color,
                    color2: isEffectivelyPlus ? draft.color2 : nil,
                    symbol: draft.symbol,
                    category: category.isEmpty ? nil : category
                ))
            }

            let secrets = UserDefaults.standard.dictionary(forKey: secretsKey) as? [String: String] ?? [:]
            let secret = secrets[word] ?? (UUID().uuidString + UUID().uuidString)
            var request = URLRequest(url: OnlineQuizConfig.sharedIndexesURL.appendingPathComponent(word))
            request.httpMethod = "PUT"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(SharedIndexRequest(
                secret: secret,
                index: SharedQuizIndex(quizzes: indexQuizzes)
            ))
            let (_, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw OnlineQuizShareError.unavailable
            }

            var updatedSecrets = secrets
            updatedSecrets[word] = secret
            var removedPreviousCodeWord = previousCodeWord.isEmpty || previousCodeWord == word
            if !previousCodeWord.isEmpty, previousCodeWord != word,
               let previousSecret = secrets[previousCodeWord] {
                var deleteRequest = URLRequest(url: OnlineQuizConfig.sharedIndexesURL.appendingPathComponent(previousCodeWord))
                deleteRequest.httpMethod = "DELETE"
                deleteRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
                deleteRequest.httpBody = try JSONEncoder().encode(["secret": previousSecret])
                do {
                    let (_, deleteResponse) = try await URLSession.shared.data(for: deleteRequest)
                    removedPreviousCodeWord = (deleteResponse as? HTTPURLResponse).map { (200..<300).contains($0.statusCode) } ?? false
                } catch {
                    removedPreviousCodeWord = false
                }
                if removedPreviousCodeWord { updatedSecrets.removeValue(forKey: previousCodeWord) }
            }
            UserDefaults.standard.set(updatedSecrets, forKey: secretsKey)
            var cache = UserDefaults.standard.dictionary(forKey: cacheKey) as? [String: Data] ?? [:]
            if removedPreviousCodeWord { cache.removeValue(forKey: previousCodeWord) }
            cache[word] = try JSONEncoder().encode(indexQuizzes.map { QuizIndexDraft(quiz: $0) })
            UserDefaults.standard.set(cache, forKey: cacheKey)
            if previousCodeWord != word {
                codeWordChangedAt = Date().timeIntervalSince1970
            }
            savedCodeWord = word
            persistedDraftCodeWord = word
            uploadedCodeWord = word
            codeWord = word
            drafts = indexQuizzes.map { QuizIndexDraft(quiz: $0) }
            message = removedPreviousCodeWord
                ? "Your index is published and saved on this device."
                : "Your new code word is live, but the previous code word may still work."
            messageIsError = false
        } catch OnlineQuizShareError.unavailable {
            message = "Couldn't save this index. That code word may already belong to someone else, or Blob storage isn't configured yet."
            messageIsError = true
        } catch {
            message = "Couldn't upload one of these quizzes. Check your connection and try again."
            messageIsError = true
        }
    }

    private func quizDataWithUploadedFormats(_ data: Data, indexWord: String) async throws -> Data {
        let decoded = try JSONDecoder().decode(ShoquizData.self, from: data)
        let requiredIDs = Set(decoded.questions.values.compactMap(\.customFormatID))
        guard !requiredIDs.isEmpty else { return data }

        guard let formats = decoded.customQuestionFormats else {
            throw OnlineQuizShareError.invalidQuiz
        }
        let usedFormats = formats.filter { requiredIDs.contains($0.id) }
        guard Set(usedFormats.map(\.id)) == requiredIDs else {
            throw OnlineQuizShareError.invalidQuiz
        }

        var formatFiles: [String: String] = [:]
        for format in usedFormats {
            let formatData = try JSONEncoder().encode(format)
            let remoteURL = try await uploadToCatbox(formatData, filename: "format-\(format.id).shoquizformat")
            formatFiles[format.id] = remoteURL.absoluteString
        }

        guard var root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw OnlineQuizShareError.invalidQuiz
        }
        root["questionFormatIndex"] = indexWord
        root["questionFormatIndexURL"] = OnlineQuizConfig.sharedIndexesURL
            .appendingPathComponent(indexWord)
            .absoluteString
        root["customQuestionFormatFiles"] = formatFiles
        return try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
    }

    private func persistDrafts() {
        guard !drafts.isEmpty, let word = QuizCodeWord.normalized(codeWord) else { return }
        var cache = UserDefaults.standard.dictionary(forKey: cacheKey) as? [String: Data] ?? [:]
        cache[word] = try? JSONEncoder().encode(drafts)
        UserDefaults.standard.set(cache, forKey: cacheKey)
    }

    private func uploadToCatbox(_ data: Data, filename: String) async throws -> URL {
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"reqtype\"\r\n\r\nfileupload\r\n".utf8))
        let safeFilename = filename.replacingOccurrences(of: "\"", with: "")
        body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"fileToUpload\"; filename=\"\(safeFilename)\"\r\nContent-Type: application/octet-stream\r\n\r\n".utf8))
        body.append(data)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        var request = URLRequest(url: URL(string: "https://catbox.moe/user/api.php")!)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        let (responseData, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let result = String(data: responseData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              let url = URL(string: result), url.host == "files.catbox.moe" else {
            throw OnlineQuizShareError.uploadFailed
        }
        return url
    }
}

private struct QuizIndexDraftEditor: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var membership = StoreManager.shared
    @Binding var draft: QuizIndexDraft
    @AppStorage("debugMeEverything") private var debugMeEverything = false
    @AppStorage("debugFakeMembership") private var debugFakeMembership = false

    private var isEffectivelyPlus: Bool {
        #if targetEnvironment(macCatalyst)
        return true
        #else
        if #available(iOS 16.0, *) {
            return membership.isPlus || debugFakeMembership || TrialManager.shared.isTrialActive
        } else {
            return true
        }
        #endif
    }

    private let symbols: [(name: String, title: LocalizedStringKey)] = [
        ("book.fill", "Book"),
        ("atom", "Science"),
        ("sparkles", "Sparkles"),
        ("music.note", "Music"),
        ("gamecontroller.fill", "Games"),
        ("radicand.squareroot", "Math"),
        ("sun.max.fill", "Sun"),
        ("map.fill", "Map"),
        ("apple.terminal.fill", "Terminal")
    ]

    private let premiumSymbols: [(name: String, title: LocalizedStringKey)] = [
        ("camera.fill", "Camera"),
        ("car.fill", "Car"),
        ("lock.fill", "Lock"),
        ("person.fill", "Person"),
        ("network", "Network"),
        ("keyboard.fill", "Keyboard"),
        ("printer.fill", "Printer"),
        ("desktopcomputer", "Desktop"),
        ("laptopcomputer", "Laptop"),
        ("figure", "Figure"),
        ("figure.2", "Two Figures")
    ]

    private var availableSymbols: [(name: String, title: LocalizedStringKey)] {
        isEffectivelyPlus ? symbols + premiumSymbols : symbols
    }

    var body: some View {
        Form {
            Section {
                RoundedRectangle(cornerRadius: 22)
                    .fill(LinearGradient(
                        colors: isEffectivelyPlus
                            ? [OnlineQuizColor.color(draft.color), OnlineQuizColor.color(draft.color2)]
                            : [OnlineQuizColor.color(draft.color)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ))
                    .frame(height: 130)
                    .overlay {
                        OnlineQuizColor.symbolImage(draft.symbol)
                            .font(.system(size: 42))
                            .foregroundStyle(.white)
                    }
                    .listRowInsets(EdgeInsets())
                    .padding(.vertical, 8)
            }

            Section("Quiz") {
                TextField("Title", text: $draft.title)
                TextField("Category", text: $draft.category)
                if let file = draft.fileURL {
                    HStack { Text("File"); Spacer(); Text(file.lastPathComponent).foregroundStyle(.secondary) }
                } else {
                    HStack { Text("File"); Spacer(); Text("Already uploaded").foregroundStyle(.secondary) }
                }
            }

            Section("Card Style") {
                Picker("Color", selection: $draft.color) {
                    ForEach(OnlineQuizColor.names, id: \.self) { Text($0.capitalized).tag($0) }
                }
                if debugMeEverything || isEffectivelyPlus {
                    Picker("Second Color", selection: $draft.color2) {
                        ForEach(OnlineQuizColor.names, id: \.self) { Text($0.capitalized).tag($0) }
                    }
                }
                Picker("Symbol", selection: $draft.symbol) {
                    ForEach(availableSymbols, id: \.name) { symbol in
                        Label(symbol.title, systemImage: symbol.name).tag(symbol.name)
                    }
                }
            }
        }
        .navigationTitle(draft.title.isEmpty ? "Quiz" : draft.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
