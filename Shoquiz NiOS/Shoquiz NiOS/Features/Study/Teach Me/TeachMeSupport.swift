//
//  TeachMeSupport.swift
//  TeachMeSupport
//
//  Created by kat on 11/22/26.
//


//
//  TeachMePane.swift
//  Shoquiz NiOS
//
//  Sidebar "Teach Me": opens straight into a chat where the tutor asks
//  which quiz you want to study, then continues in TeachMeChatView.
//  On iPhone/iPad there's also a "Scan a worksheet" option that photographs
//  a sheet and hands it to TeachMeSheetChatView (hints only, no answers).
//

import SwiftUI

// MARK: - Availability (safe to call on any iOS version)

enum TeachMeSupport {
    /// True when the Teach Me sidebar item should exist.
    static var isAvailable: Bool { ShoquizAI.isAvailable }
}

// MARK: - .shoquizn -> [TeachMeItem]

enum TeachMeQuizLoader {
    struct Loaded {
        let title: String
        let items: [TeachMeItem]
    }

    private static func strings(_ q: [String: Any], _ key: String) -> [String] {
        (q[key] as? [String] ?? [])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// Reads a .shoquizn (JSON) file. Returns nil if it can't be read.
    static func load(url: URL) -> Loaded? {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }

        guard let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let questions = root["questions"] as? [String: Any]
        else { return nil }

        let title = (root["title"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackTitle = url.deletingPathExtension().lastPathComponent

        let ordered = questions.sorted { a, b in
            let oa = ((a.value as? [String: Any])?["order"] as? Int) ?? Int.max
            let ob = ((b.value as? [String: Any])?["order"] as? Int) ?? Int.max
            return oa < ob
        }

        var items: [TeachMeItem] = []
        for (_, value) in ordered {
            guard let q = value as? [String: Any],
                  let type = (q["type"] as? [String])?.first else { continue }

            switch type {
            case "typed":
                if let prompt = strings(q, "prompts").first {
                    let answers = strings(q, "answers")
                    if !answers.isEmpty {
                        items.append(TeachMeItem(
                            question: prompt,
                            yourAnswer: nil,
                            correctAnswer: answers.joined(separator: " or ")
                        ))
                    }
                }
            case "explain":
                if let prompt = strings(q, "prompts").first,
                   let answer = strings(q, "answers").first {
                    items.append(TeachMeItem(question: prompt, yourAnswer: nil, correctAnswer: answer))
                }
            case "2choice":
                if let prompt = strings(q, "prompts").first,
                   let answer = strings(q, "checkanswers").first {
                    items.append(TeachMeItem(question: prompt, yourAnswer: nil, correctAnswer: answer))
                }
            case "blank":
                if let blank = strings(q, "blank").first {
                    let start = strings(q, "start").first ?? ""
                    let end = strings(q, "end").first ?? ""
                    let prompt = [start, "____", end].filter { !$0.isEmpty }.joined(separator: " ")
                    items.append(TeachMeItem(question: prompt, yourAnswer: nil, correctAnswer: blank))
                }
            case "html":
                if let prompt = strings(q, "prompts").first,
                   let code = strings(q, "refrence").first {   // sic: the file format spells it this way
                    items.append(TeachMeItem(question: prompt, yourAnswer: nil, correctAnswer: code))
                }
            default:
                continue
            }
        }

        return Loaded(
            title: (title?.isEmpty == false) ? title! : fallbackTitle,
            items: items
        )
    }
}

// MARK: - Pane

@available(iOS 16.0, *)
struct TeachMePane: View {
    let userName: String

    private struct Candidate: Identifiable {
        let id: String
        let name: String
        let resolve: () -> URL?
    }

    private struct Session: Identifiable {
        let id = UUID()
        let title: String
        let items: [TeachMeItem]
        let prelude: [TeachMeMessage]
    }

    @State private var session: Session?
    @State private var messages: [TeachMeMessage] = []
    @State private var candidates: [Candidate] = []
    @State private var input = ""
    @State private var showImporter = false
    @State private var showCamera = false
    @State private var sheetText: String?

    private var firstName: String {
        userName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        Group {
            if !TeachMeAvailability.isAvailable {
                Text("Your selected AI model isn't available right now. Choose another model in Settings.")
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let sheetText {
                TeachMeSheetChatView(sheetText: sheetText, onPickAnother: { reset() })
            } else if let session {
                TeachMeChatView(
                    items: session.items,
                    mode: .wholeQuiz,
                    quizTitle: session.title,
                    userName: userName,
                    examDate: nil,
                    prelude: session.prelude,
                    onPickAnother: { reset() }
                )
                .id(session.id)
            } else {
                picker
            }
        }
        .navigationTitle("Teach Me")
#if targetEnvironment(macCatalyst)
        .fileImporter(isPresented: $showImporter, allowedContentTypes: MacQuizTypes.all) { result in
            if case .success(let url) = result {
                choose(name: url.deletingPathExtension().lastPathComponent, url: url)
            }
        }
#endif
        .fullScreenCover(isPresented: $showCamera) {
            SheetCameraPicker { img in scan(img) }
                .ignoresSafeArea()
        }
        .onAppear { if messages.isEmpty { reset() } }
    }

    // MARK: Picker chat

    private var picker: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(messages) { m in
                            bubble(m).id(m.id)
                        }
                        Color.clear.frame(height: 1).id("bottom")
                    }
                    .padding(.horizontal)
                    .padding(.top, 12)
                }
                .onChange(of: messages.count) { _ in
                    withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                }
            }

            VStack(spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if SheetScan.isAvailable {
                            chip("Scan a worksheet", systemImage: "camera.viewfinder") {
                                showCamera = true
                            }
                        }
#if targetEnvironment(macCatalyst)
                        chip("Choose a file…", systemImage: "folder") { showImporter = true }
#endif
                        ForEach(candidates) { c in
                            chip(c.name, systemImage: "doc.text") {
                                choose(name: c.name, url: c.resolve())
                            }
                        }
                    }
                    .padding(.horizontal)
                }

                HStack(alignment: .bottom, spacing: 10) {
                    TextField("Type a quiz name…", text: $input, axis: .vertical)
                        .lineLimit(1...3)
                        .textFieldStyle(.plain)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    .shoquizGlassEffect(.interactive, in: RoundedRectangle(cornerRadius: 20), fallback: .thinMaterial)
                        .onSubmit { submitTyped() }

                    Button {
                        submitTyped()
                    } label: {
                        Image(systemName: "arrow.up").font(.title)
                    }
                    .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            .shoquizGlassProminentButtonStyle()
                .padding(.horizontal)
                .padding(.bottom, 8)
            }
            .padding(.top, 6)
            .background(.bar)
        }
    }

    private func chip(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
        }
        .buttonStyle(.plain)
        .shoquizGlassEffect(.interactive, in: RoundedRectangle(cornerRadius: 16), fallback: .thinMaterial)
    }

    @ViewBuilder
    private func bubble(_ m: TeachMeMessage) -> some View {
        VStack(alignment: m.isUser ? .trailing : .leading, spacing: 8) {
            Text(m.text)
                .padding(10)
                .foregroundStyle(m.isUser ? .white : .primary)
                .shoquizGlassEffect(
                    m.isUser ? .accentTinted : .regular,
                    in: RoundedRectangle(cornerRadius: 14),
                    fallback: m.isUser ? Color.accentColor : Color(.secondarySystemBackground)
                )
        }
        .frame(maxWidth: .infinity, alignment: m.isUser ? .trailing : .leading)
    }

    // MARK: Flow

    private func reset() {
        sheetText = nil
        session = nil
        input = ""
        refreshCandidates()
        let hi = firstName.isEmpty ? "Hi!" : "Hi \(firstName)!"
#if targetEnvironment(macCatalyst)
        let how = "Pick one below, choose a file, or type its name."
#else
        let how = "Pick one below, scan a worksheet, or type its name."
#endif
        messages = [
            TeachMeMessage(
                isUser: false,
                text: "\(hi) 👋 Which quiz do you want to work on? \(how)"
            )
        ]
    }

    private func refreshCandidates() {
        var seen = Set<String>()
        var found: [Candidate] = []

#if targetEnvironment(macCatalyst)
        // Recents first (only the format we can read here).
        for r in MacRecentQuizzes.shared.items where r.path.lowercased().hasSuffix(".shoquizn") {
            guard seen.insert(r.path).inserted else { continue }
            found.append(Candidate(id: r.path, name: r.name) { MacRecentQuizzes.shared.resolve(r) })
        }
        let folders = [MacSaveFolder.url, ShoquizViewModel.docs]
#else
        let folders = [ShoquizViewModel.docs]
#endif

        // Then quizzes sitting in the save folder / library folder.
        for folder in folders {
            let files = ((try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: nil
            )) ?? [])
                .filter { $0.pathExtension.lowercased() == "shoquizn" }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }

            for f in files {
                let path = f.standardizedFileURL.path
                guard seen.insert(path).inserted else { continue }
                found.append(Candidate(id: path, name: f.deletingPathExtension().lastPathComponent) { f })
            }
        }

        candidates = Array(found.prefix(12))
    }

    private func submitTyped() {
        let t = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        input = ""

        let match = candidates.first { $0.name.caseInsensitiveCompare(t) == .orderedSame }
            ?? candidates.first { $0.name.localizedCaseInsensitiveContains(t) }

        if let match {
            choose(name: match.name, url: match.resolve())
        } else {
            messages.append(TeachMeMessage(isUser: true, text: t))
            messages.append(TeachMeMessage(
                isUser: false,
                text: "I couldn't find a quiz called “\(t)”. Pick one below or choose a file."
            ))
        }
    }

    private func choose(name: String, url: URL?) {
        messages.append(TeachMeMessage(isUser: true, text: name))

        guard let url,
              let loaded = TeachMeQuizLoader.load(url: url),
              !loaded.items.isEmpty
        else {
            messages.append(TeachMeMessage(
                isUser: false,
                text: "I couldn't read any questions from “\(name)”. Try a different quiz (.shoquizn)."
            ))
            return
        }

        let n = loaded.items.count
        messages.append(TeachMeMessage(
            isUser: false,
            text: "Great, “\(loaded.title)” has \(n) question\(n == 1 ? "" : "s"). Let's go through them!"
        ))

        session = Session(title: loaded.title, items: loaded.items, prelude: messages)
    }

    /// Reads the photographed worksheet with OCR, then opens the hint-only tutor chat.
    private func scan(_ image: UIImage) {
        messages.append(TeachMeMessage(isUser: true, text: "📷 Scanned a worksheet"))
        Task {
            let text = await SheetOCR.text(from: image)
            if text.trimmingCharacters(in: .whitespacesAndNewlines).count < 10 {
                messages.append(TeachMeMessage(
                    isUser: false,
                    text: "I couldn't read much on that photo. Try again with good light and the sheet flat."
                ))
            } else {
                sheetText = text
            }
        }
    }
}
