//
//  ConverterView.swift
//  ConverterView
//
//  Created by kat on 9/28/26.
//


import SwiftUI
import UIKit
import UniformTypeIdentifiers

// Replaces ShareLink (iOS 16+) so this works on older deployment targets.
struct ConverterShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

struct ConverterShareTarget: Identifiable {
    let id = UUID()
    let url: URL
}

struct ConverterView: View {
    /// Optional: called after a quiz is added to the library so your library screen can refresh.
    var onSaveToLibrary: (() -> Void)? = nil

    struct LibraryEntry: Identifiable {
        let id: String          // file name without extension
        let quiz: CQuiz
    }

    struct Item: Identifiable {
        let id = UUID()
        var name: String
        var data: Data?
        var format: ConvFormat?
        var quiz: CQuiz?
        var importNotes: [String] = []
        var exportNotes: [String] = []
        var output: URL?
        var error: String?
    }

    @State private var target: ConvFormat = .kahoot
    @State private var opts = ConvOptions()
    @State private var items: [Item] = []
    @State private var library: [LibraryEntry] = []
    @State private var picking = false
    @State private var share: ConverterShareTarget?
    @State private var showAlert = false
    @State private var alertText = ""

    var body: some View {
        List {
            Section(header: Text("Convert to")) {
                Picker("Format", selection: $target) {
                    ForEach(ConvFormat.allCases) { f in
                        Label(f.title, systemImage: f.icon).tag(f)
                    }
                }
                .classicInlinePickerStyle()
                .labelsHidden()
                Text(target.howTo).font(.footnote).foregroundColor(.secondary)
            }

            Section(header: Text("Quizzes")) {
                Button { picking = true } label: { Label("Choose files…", systemImage: "folder") }
                if !library.isEmpty {
                    Menu {
                        ForEach(library) { entry in
                            Button(entry.id) { add(entry) }
                        }
                    } label: { Label("From my Shoquiz library", systemImage: "books.vertical") }
                }
                ForEach(items) { row($0) }
                    .onDelete { items.remove(atOffsets: $0) }
            }

    //        Section(
      //          header: Text("Options"),
        //        footer: Text("Accepts .shoquizn, .xlsx (Kahoot), .csv (Blooket), .apkg (Anki) and .html made by Shoquiz.")
          //  ) {
            //    Stepper("Default timer: \(opts.defaultTime)s", value: $opts.defaultTime, in: 5...120, step: 5)
              //  Toggle("Shuffle answer order", isOn: $opts.shuffleAnswers)
                // Toggle("Turn flashcards into multiple choice", isOn: $opts.flashcardsToChoice)
         //   }
        }
        .navigationTitle("Converter")
        .onAppear { loadLibrary() }
        .fileImporter(isPresented: $picking, allowedContentTypes: [UTType.item], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { load(urls) }
        }
        .sheet(item: $share) { ConverterShareSheet(url: $0.url) }
        .alert("Converter", isPresented: $showAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(alertText)
        }
        .onChange(of: opts) { _ in refresh() }
        .onChange(of: target) { _ in refresh() }
    }

    @ViewBuilder
    private func row(_ item: Item) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name).font(.headline)
                    Text("\(item.format?.title ?? "Shoquiz library") → \(target.title) · \(item.quiz?.questions.count ?? 0) questions")
                        .font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                if let url = item.output {
                    Button { share = ConverterShareTarget(url: url) } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
            if let e = item.error {
                Label(e, systemImage: "xmark.octagon.fill").font(.caption).foregroundColor(.red)
            }
            ForEach(Array((item.importNotes + item.exportNotes).enumerated()), id: \.offset) { _, note in
                Label(note, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundColor(.orange)
            }
            if let qz = item.quiz, item.format != nil {
                Button("Add to my library") { saveToLibrary(qz) }.font(.caption)
            }
        }
        .buttonStyle(.borderless)
    }

    // MARK: Library (the .shoquizn files QuizMakerView saves in Documents)

    private var docsURL: URL {
        ShoquizViewModel.docs
    }

    private func loadLibrary() {
        let files = (try? FileManager.default.contentsOfDirectory(at: docsURL, includingPropertiesForKeys: nil)) ?? []
        var found: [LibraryEntry] = []
        for url in files where url.pathExtension.lowercased() == "shoquizn" {
            let name = url.deletingPathExtension().lastPathComponent
            if let data = try? Data(contentsOf: url),
               let result = try? ShoquizCodec.decode(data, name: name) {
                found.append(LibraryEntry(id: name, quiz: result.0))
            }
        }
        library = found.sorted { $0.id < $1.id }
    }

    private func saveToLibrary(_ quiz: CQuiz) {
        do {
            let (data, _) = try ShoquizCodec.encode(quiz)
            let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>")
            let raw = quiz.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let base = (raw.isEmpty ? "Untitled Quiz" : raw).components(separatedBy: invalid).joined(separator: "-")

            var candidate = "\(base).shoquizn"
            var attempt = 2
            while FileManager.default.fileExists(atPath: docsURL.appendingPathComponent(candidate).path) {
                candidate = "\(base) \(attempt).shoquizn"
                attempt += 1
            }
            try data.write(to: docsURL.appendingPathComponent(candidate), options: .atomic)
            alertText = "Saved as \(candidate). You'll find it in your Library."
            loadLibrary()
            onSaveToLibrary?()
        } catch {
            alertText = "Couldn't save: \(error.localizedDescription)"
        }
        showAlert = true
    }

    // MARK: Loading & converting

    private func load(_ urls: [URL]) {
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let name = url.deletingPathExtension().lastPathComponent
            if let fmt = Converter.detect(url), let data = try? Data(contentsOf: url) {
                items.append(Item(name: name, data: data, format: fmt))
            } else {
                items.append(Item(name: name, error: "Can't read .\(url.pathExtension) files."))
            }
        }
        refresh()
    }

    private func add(_ entry: LibraryEntry) {
        items.append(Item(name: entry.id, quiz: entry.quiz))
        refresh()
    }

    private func refresh() {
        for i in items.indices {
            var item = items[i]
            guard item.data != nil || item.quiz != nil else { continue }
            item.error = nil; item.output = nil; item.exportNotes = []
            do {
                if let data = item.data, let fmt = item.format {
                    let (q, notes) = try Converter.decode(data, as: fmt, name: item.name, opts: opts)
                    item.quiz = q; item.importNotes = notes
                }
                if var quiz = item.quiz {
                    if opts.shuffleAnswers { quiz = Converter.shuffled(quiz) }
                    let (out, notes) = try Converter.encode(quiz, to: target)
                    let base = (quiz.title.isEmpty ? item.name : quiz.title)
                        .components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|")).joined(separator: "-")
                    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
                    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    let file = dir.appendingPathComponent("\(base).\(target.ext)")
                    try out.write(to: file)
                    item.output = file
                    item.exportNotes = notes
                }
            } catch {
                item.error = error.localizedDescription
            }
            items[i] = item
        }
    }
}

#Preview { NavigationView { ConverterView() } }
