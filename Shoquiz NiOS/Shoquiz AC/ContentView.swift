//
//  ContentView.swift
//  ContentView
//
//  Created by kat.
//
import SwiftUI
import UIKit

/// Fixed App Clip experiment values. This target never requests remote flags,
/// creates experiment assignments, or derives behavior from premium status.
enum ClipAB {
    static let values: [String: Bool] = [
        "AB_showGearVariant": false,
        "AB_worksheetscanlibrary": false,
        "AB_refreshintoolbar": true,
        "AB_engagement": true,
        "AB_foldernavi": true,
        "AB_nonscroll": false,
        "AB_symbolsplus": false,
        "AB_cardexpand": true,
        "AB_cardexpandre": true,
        "AB_circlelist": true,
        "AB_relayout": true,
        "glassyscan": true,
        "glassyanki": false,
        "ab_liquidGlassFolderCards": true,
        "explanationunsup": true
    ]

    static func isOn(_ key: String) -> Bool { values[key] == true }
    static let showGearVariant = isOn("AB_showGearVariant")
    static let refreshInToolbar = isOn("AB_refreshintoolbar")
    static let engagement = isOn("AB_engagement")
    static let cardExpand = isOn("AB_cardexpand")
    static let cardExpandRe = isOn("AB_cardexpandre")
    static let liquidGlassFolderCards = isOn("ab_liquidGlassFolderCards")
}

struct ClipQuestion: Identifiable {
    let id: String
    let prompt: String
    let type: [String]
    let answers: [String]
    let correctChoices: [String]
    let wrongChoices: [String]
    let blankStart: String
    let blankEnd: String
    let reference: String

    var isTextEntry: Bool {
        type.contains("typed") || type.contains("explain") || type.contains("blank") || type.contains("html")
    }

    var options: [String] {
        let values = correctChoices + wrongChoices
        var seen = Set<String>()
        return values.filter { seen.insert($0.lowercased()).inserted }
    }

    var correctAnswers: [String] {
        if type.contains("blank") { return answers }
        if type.contains("html") { return reference.isEmpty ? answers : [reference] }
        if type.contains("typed") || type.contains("explain") { return answers }
        return correctChoices
    }

    var studyAnswer: String {
        if type.contains("blank") { return answers.first ?? "" }
        if type.contains("html") { return reference }
        return ([correctChoices.first].compactMap { $0 } + [answers.first].compactMap { $0 })
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}

struct ClipQuiz: Identifiable {
    let id: String
    let title: String
    let questions: [ClipQuestion]

    static func loadBundled() -> [ClipQuiz] {
        let urls = Bundle.main.urls(forResourcesWithExtension: "shoquizn", subdirectory: nil) ?? []
        return urls.compactMap { url in
            guard let data = try? Data(contentsOf: url),
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let rawQuestions = root["questions"] as? [String: Any] else { return nil }

            let questions = rawQuestions.compactMap { key, raw -> ClipQuestion? in
                guard let item = raw as? [String: Any] else { return nil }
                func strings(_ key: String) -> [String] {
                    if let values = item[key] as? [String] { return values }
                    if let value = item[key] as? String { return [value] }
                    return []
                }
                func split(_ values: [String]) -> [String] {
                    values.flatMap { $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } }
                        .filter { !$0.isEmpty }
                }

                let type = strings("type")
                let prompt = strings("prompts").first ?? key
                let answerValues = strings("answers")
                let choices = split(strings("checkanswers"))
                let start = strings("start").first ?? ""
                let end = strings("end").first ?? ""
                let inferredBlank: (String, String) = {
                    guard type.contains("blank"), let range = prompt.range(of: "_{2,}", options: .regularExpression) else { return (start, end) }
                    return (start.isEmpty ? String(prompt[..<range.lowerBound]).trimmingCharacters(in: .whitespaces) : start,
                            end.isEmpty ? String(prompt[range.upperBound...]).trimmingCharacters(in: .whitespaces) : end)
                }()

                return ClipQuestion(
                    id: key,
                    prompt: prompt,
                    type: type,
                    answers: answerValues.isEmpty ? split(strings("blank")) : answerValues,
                    correctChoices: choices,
                    wrongChoices: split(strings("wronganswers")),
                    blankStart: inferredBlank.0,
                    blankEnd: inferredBlank.1,
                    reference: strings("refrence").first ?? ""
                )
            }
            .sorted { $0.id.localizedCaseInsensitiveCompare($1.id) == .orderedAscending }

            guard !questions.isEmpty else { return nil }
            let filename = url.deletingPathExtension().lastPathComponent
            let title = filename.hasSuffix("ㅤ")
                ? String(filename.dropLast("ㅤ".count)).trimmingCharacters(in: .whitespaces)
                : filename
            return ClipQuiz(id: url.lastPathComponent, title: title, questions: questions)
        }
        .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }
}

enum ClipSessionKind: Equatable { case quiz, study }

private struct ClipSession: Identifiable {
    let quiz: ClipQuiz
    let kind: ClipSessionKind
    var id: String { "\(quiz.id)-\(kind == .quiz ? "quiz" : "study")" }
}

struct ClipQuizResult: Identifiable {
    let id = UUID()
    let question: ClipQuestion
    let response: String
    let isCorrect: Bool
}

struct ContentView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @AppStorage("clip.cleanMode") private var cleanMode = false
    @AppStorage("clip.studyFlashcards") private var studyFlashcards = false
    @AppStorage("useListLayout") private var useListLayout = false
    @State private var quizzes = ClipQuiz.loadBundled()
    @State private var selectedQuiz: ClipQuiz?
    @State private var activeSession: ClipSession?
    @State private var searchText = ""
    @State private var showSettings = false
    @State private var showFullApp = false
    @State private var selectedTab = 0
    @State private var cardColors: [String: Int] = [:]
    @State private var cardSymbols: [String: Int] = [:]
    @State private var expandedCards: Set<String> = []
    @State private var pinnedQuizzes: Set<String> = []

    private let palette: [Color] = [.red, .orange, .yellow, .green, .mint, .teal, .cyan, .blue, .indigo, .purple, .pink, .brown]
    private let symbols = ["book.fill", "radicand.squareroot", "gamecontroller.fill", "apple.terminal.fill", "atom", "music.note", "sparkles"]

    private var filteredQuizzes: [ClipQuiz] {
        guard !searchText.isEmpty else { return quizzes }
        return quizzes.filter { $0.title.localizedCaseInsensitiveContains(searchText) }
    }

    private var pinnedBundledQuizzes: [ClipQuiz] {
        quizzes.filter { isPinned($0) }
    }

    var body: some View {
        Group {
            if #available(iOS 26.0, *) {
                TabView(selection: $selectedTab) {
                    Tab("Library", systemImage: "folder.fill", value: 0) {
                        libraryScreen
                    }
                    Tab("Search", systemImage: "magnifyingglass", value: 1, role: .search) {
                        searchScreen
                    }
                }
                .searchable(text: $searchText)
                .tabViewSearchActivation(.searchTabSelection)
            } else {
                libraryScreen
            }
        }
        .tint(.accentColor)
        .fullScreenCover(item: $activeSession) { session in
            ClipSessionView(quiz: session.quiz, kind: session.kind, flashcards: studyFlashcards)
        }
        .sheet(isPresented: $showSettings) { settingsSheet }
        .sheet(isPresented: $showFullApp) { ClipFullAppView() }
        .confirmationDialog(selectedQuiz?.title ?? "Quiz", isPresented: Binding(
            get: { selectedQuiz != nil },
            set: { if !$0 { selectedQuiz = nil } }
        ), presenting: selectedQuiz) { quiz in
            Button("Open in Quiz") { activeSession = ClipSession(quiz: quiz, kind: .quiz) }
            Button("Open in Study") { activeSession = ClipSession(quiz: quiz, kind: .study) }
            Button("Cancel", role: .cancel) { }
        }
    }

    private var libraryScreen: some View {
        NavigationStack {
            quizList(filteredQuizzes)
                .navigationTitle("Library")
                .modifier(ClipLibrarySearchableModifier(text: $searchText))
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Full App") { showFullApp = true }
                    }
                }
                .background(Color(uiColor: .systemGroupedBackground))
        }
    }

    private var searchScreen: some View {
        NavigationStack {
            Group {
                if searchText.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 40))
                            .foregroundStyle(.secondary)
                        Text("Search Library").font(.headline)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    quizList(filteredQuizzes)
                }
            }
            .navigationTitle("Search")
            .background(Color(uiColor: .systemGroupedBackground))
        }
    }

    @ViewBuilder
    private func quizList(_ items: [ClipQuiz]) -> some View {
        if items.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: searchText.isEmpty ? "folder" : "magnifyingglass")
                    .font(.system(size: 40)).foregroundStyle(.secondary)
                Text(searchText.isEmpty ? "Library is Empty" : "No Results").font(.headline)
                Text(searchText.isEmpty ? "No quizzes are included in this App Clip." : "No quizzes match your search.")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding()
        } else {
            if horizontalSizeClass == .regular && !useListLayout {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 110, maximum: 140), spacing: 12)], spacing: 16) {
                        ForEach(items) { quiz in quizGridCard(quiz) }
                    }
                    .padding()
                }
            } else {
                List {
                    if searchText.isEmpty && !pinnedBundledQuizzes.isEmpty {
                        Section("Pinned") {
                            ForEach(pinnedBundledQuizzes) { quiz in quizRow(quiz) }
                        }
                    }
                    ForEach(items) { quiz in quizRow(quiz) }
                }
                .listStyle(.insetGrouped)
            }
        }
    }

    private func quizRow(_ quiz: ClipQuiz) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                selectedQuiz = quiz
            } label: {
                HStack(spacing: 16) {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(palette[colorIndex(for: quiz)])
                        .frame(width: 60, height: 60)
                        .overlay {
                            cardSymbol(symbolIndex(for: quiz))
                                .font(.title2).foregroundStyle(.white)
                        }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 4) {
                            if isPinned(quiz) {
                                Image(systemName: "pin.fill")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Text(quiz.title)
                                .font(cleanMode ? .subheadline : .headline)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                        }
                        if !cleanMode {
                            Text("SHOQUIZN")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 4)
                    if ClipAB.cardExpand && ClipAB.cardExpandRe {
                        Button {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { toggleExpanded(quiz) }
                        } label: {
                            Image(systemName: expandedCards.contains(quiz.id) ? "chevron.up" : "chevron.right")
                                .foregroundStyle(.secondary)
                                .frame(width: 36, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    } else {
                        Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                    }
                }
                .padding(.vertical, cleanMode ? 2 : 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button { activeSession = ClipSession(quiz: quiz, kind: .quiz) } label: {
                    Label("Open in Quiz", systemImage: "play.fill")
                }
                Button { activeSession = ClipSession(quiz: quiz, kind: .study) } label: {
                    Label("Open in Study", systemImage: "rectangle.on.rectangle")
                }
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { toggleExpanded(quiz) }
                } label: {
                    Label(expandedCards.contains(quiz.id) ? "Hide Color & Symbol" : "Color & Symbol", systemImage: "slider.horizontal.3")
                }
               // Button {
                 //   togglePin(quiz)
              //  } label: {
                //    Label(isPinned(quiz) ? "Unpin" : "Pin", systemImage: isPinned(quiz) ? "pin.slash.fill" : "pin.fill")
              //  }
                if !isUnshareable(quiz), let url = bundleURL(for: quiz) {
                    ShareLink(item: url) {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                }
            }
            if expandedCards.contains(quiz.id), ClipAB.cardExpand {
                cardExpandControls(for: quiz)
                    .padding(.leading, 76)
                    .padding(.bottom, 8)
            }
        }
        .listRowSeparator(.visible)
    }

    private func quizGridCard(_ quiz: ClipQuiz) -> some View {
        VStack(spacing: 0) {
            Button { selectedQuiz = quiz } label: {
                VStack(spacing: 6) {
                    ZStack(alignment: .topTrailing) {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(palette[colorIndex(for: quiz)])
                            .frame(height: 60)
                            .frame(maxWidth: .infinity)
                            .overlay {
                                cardSymbol(symbolIndex(for: quiz))
                                    .font(.title3).foregroundStyle(.white)
                            }
                        if isPinned(quiz) {
                            Image(systemName: "pin.fill")
                                .font(.caption2)
                                .foregroundStyle(.white)
                                .padding(4)
                        }
                    }
                    VStack(spacing: 1) {
                        Text(quiz.title).font(.subheadline).lineLimit(1)
                        if !cleanMode {
                            Text("SHOQUIZN").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(10)
                .modifier(ClipLibraryCardSurface(useGlass: ClipAB.liquidGlassFolderCards))
                .contentShape(RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain)
            .contextMenu { quizContextMenu(quiz) }
            if expandedCards.contains(quiz.id), ClipAB.cardExpand {
                cardExpandControls(for: quiz).padding(.horizontal, 10).padding(.bottom, 8)
            }
        }
    }

    @ViewBuilder
    private func quizContextMenu(_ quiz: ClipQuiz) -> some View {
        Button { activeSession = ClipSession(quiz: quiz, kind: .quiz) } label: {
            Label("Open in Quiz", systemImage: "play.fill")
        }
        Button { activeSession = ClipSession(quiz: quiz, kind: .study) } label: {
            Label("Open in Study", systemImage: "rectangle.on.rectangle")
        }
        Button { withAnimation { toggleExpanded(quiz) } } label: {
            Label(expandedCards.contains(quiz.id) ? "Hide Color & Symbol" : "Color & Symbol", systemImage: "slider.horizontal.3")
        }
        Button { togglePin(quiz) } label: {
            Label(isPinned(quiz) ? "Unpin" : "Pin", systemImage: isPinned(quiz) ? "pin.slash.fill" : "pin.fill")
        }
        if !isUnshareable(quiz), let url = bundleURL(for: quiz) {
            ShareLink(item: url) { Label("Share", systemImage: "square.and.arrow.up") }
        }
    }

    private func cardExpandControls(for quiz: ClipQuiz) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Color").font(.caption2).foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(palette.indices, id: \.self) { index in
                        Circle().fill(palette[index]).frame(width: 28, height: 28)
                            .overlay { if colorIndex(for: quiz) == index { Circle().stroke(Color.primary, lineWidth: 2) } }
                            .onTapGesture {
                                cardColors[quiz.id] = index
                                UserDefaults.standard.set(index, forKey: "quizColor-\(quiz.id)")
                            }
                    }
                }
            }
            Text("Symbol").font(.caption2).foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(symbols.indices, id: \.self) { index in
                        Image(systemName: symbols[index]).font(.title3).frame(width: 32, height: 32)
                            .background(Circle().fill(cardSymbols[quiz.id] == index ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.12)))
                            .onTapGesture {
                                cardSymbols[quiz.id] = index
                                UserDefaults.standard.set(index, forKey: "quizSymbol-\(quiz.id)")
                            }
                    }
                }
            }
        }
        .padding(.top, 6)
        .padding(.horizontal, 4)
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    private func colorIndex(for quiz: ClipQuiz) -> Int {
        if let index = cardColors[quiz.id] { return index }
        let key = "quizColor-\(quiz.id)"
        if let index = UserDefaults.standard.object(forKey: key) as? Int,
           palette.indices.contains(index) {
            return index
        }
        let index = Int.random(in: palette.indices)
        UserDefaults.standard.set(index, forKey: key)
        return index
    }

    private func symbolIndex(for quiz: ClipQuiz) -> Int {
        if let index = cardSymbols[quiz.id] { return index }
        let key = "quizSymbol-\(quiz.id)"
        let index = UserDefaults.standard.object(forKey: key) as? Int ?? 0
        return symbols.indices.contains(index) ? index : 0
    }

    @ViewBuilder
    private func cardSymbol(_ index: Int) -> some View {
        if index == 1 {
            if #available(iOS 26.1, *) { Image(systemName: symbols[index]) }
            else { Image(symbols[index]) }
        } else if index == 3 {
            if #available(iOS 17.0, *) { Image(systemName: symbols[index]) }
            else { Image(symbols[index]) }
        } else {
            Image(systemName: symbols[index])
        }
    }

    private func toggleExpanded(_ quiz: ClipQuiz) {
        if expandedCards.contains(quiz.id) { expandedCards.remove(quiz.id) }
        else { expandedCards.insert(quiz.id) }
    }

    private func pinKey(for quiz: ClipQuiz) -> String { "quizPinned-\(quiz.id)" }
    private func isPinned(_ quiz: ClipQuiz) -> Bool {
        pinnedQuizzes.contains(quiz.id) || UserDefaults.standard.bool(forKey: pinKey(for: quiz))
    }
    private func togglePin(_ quiz: ClipQuiz) {
        let pinned = !isPinned(quiz)
        UserDefaults.standard.set(pinned, forKey: pinKey(for: quiz))
        if pinned { pinnedQuizzes.insert(quiz.id) }
        else { pinnedQuizzes.remove(quiz.id) }
    }
    private func isUnshareable(_ quiz: ClipQuiz) -> Bool {
        (quiz.id as NSString).deletingPathExtension.hasSuffix("ㅤ")
    }
    private func bundleURL(for quiz: ClipQuiz) -> URL? {
        Bundle.main.url(forResource: (quiz.id as NSString).deletingPathExtension, withExtension: "shoquizn")
    }

    private var settingsSheet: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Clean Mode", isOn: $cleanMode)
                    Toggle("Study Mode Flashcards", isOn: $studyFlashcards)
                } footer: {
                    Text("These settings apply to quizzes opened in the App Clip.")
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showSettings = false }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

struct ClipFullAppView: View {
    @Environment(\.dismiss) private var dismiss
    private let appStoreURL = URL(string: "https://apps.apple.com/us/app/shoquiz/id6822096784")!

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Image(systemName: "books.vertical.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(.tint)
                Text("Get the Full App")
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                Text("Get the full Shoquiz app for more ways to create, organize, and study quizzes.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Link(destination: appStoreURL) {
                    Text("Download Shoquiz")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            .padding(28)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

private struct ClipLibrarySearchableModifier: ViewModifier {
    @Binding var text: String

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
        } else {
            content.searchable(text: $text, prompt: "Search Library")
        }
    }
}

private struct ClipLibraryCardSurface: ViewModifier {
    let useGlass: Bool
    private let shape = RoundedRectangle(cornerRadius: 16)

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), useGlass {
            content.glassEffect(.regular.interactive(), in: shape)
        } else {
            content.background(.thinMaterial, in: shape)
        }
    }
}

