//
//  QuizCatalog.swift
//  Git-Y
//
//  Created by kat on 11/29/26.
//


import SwiftUI
import AppKit

// MARK: - Colors and symbols the app supports

struct QuizSummary {
    let title: String
    let category: String
    let color: Color
    let color2: Color?
    let symbol: String
}

enum QuizCatalog {
    static let colors = [
        "red", "orange", "yellow", "green", "mint", "teal",
        "cyan", "blue", "indigo", "purple", "pink", "brown"
    ]

    struct Symbol: Hashable {
        let name: String
        let plusOnly: Bool
    }

    private static let standardSymbols = [
        "book.fill", "radicand.squareroot", "gamecontroller.fill",
        "apple.terminal.fill", "atom", "music.note", "sparkles"
    ]

    private static let plusSymbols = [
        "map.fill", "sun.max.fill", "camera.fill", "car.fill", "lock.fill",
        "person.fill", "network", "keyboard.fill", "printer.fill",
        "desktopcomputer", "laptopcomputer", "figure", "figure.2"
    ]

    static let symbols: [Symbol] =
        standardSymbols.map { Symbol(name: $0, plusOnly: false) }
        + plusSymbols.map { Symbol(name: $0, plusOnly: true) }

    static let symbolNames = Set(standardSymbols + plusSymbols)

    static func color(_ name: String) -> Color {
        switch name {
        case "red": .red
        case "orange": .orange
        case "yellow": .yellow
        case "green": .green
        case "mint": .mint
        case "teal": .teal
        case "cyan": .cyan
        case "blue": .blue
        case "indigo": .indigo
        case "purple": .purple
        case "pink": .pink
        case "brown": .brown
        default: .gray
        }
    }

    private static let textKeys: Set<String> = [
        "title", "name", "subtitle", "description", "id", "slug", "label", "file", "path", "url", "category"
    ]

    static func isColorField(_ key: String, _ value: String) -> Bool {
        let k = key.lowercased()
        if k.contains("color") || k.contains("colour") { return true }
        return !textKeys.contains(k) && colors.contains(value)
    }

    static func isSymbolField(_ key: String, _ value: String) -> Bool {
        let k = key.lowercased()
        if k.contains("symbol") || k.hasSuffix("icon") { return true }
        return !textKeys.contains(k) && symbolNames.contains(value)
    }

    /// "dyld Closure Exploit" -> "dyld_closure_exploit"
    static func slug(_ s: String) -> String {
        var out = ""
        var lastWasSeparator = false
        for ch in s.lowercased().unicodeScalars {
            if ch.isASCII, CharacterSet.alphanumerics.contains(ch) {
                out.unicodeScalars.append(ch)
                lastWasSeparator = false
            } else if !lastWasSeparator, !out.isEmpty {
                out += "_"
                lastWasSeparator = true
            }
        }
        return out.trimmingCharacters(in: CharacterSet(charactersIn: "_"))
    }

    static func describe(_ e: QuizEntry) -> QuizSummary {
        let title = e.string("title").isEmpty
            ? (e.string("id").isEmpty ? "Untitled" : e.string("id"))
            : e.string("title")
        let c1 = colors.contains(e.string("color")) ? color(e.string("color")) : Color.gray
        let c2raw = e.string("color2")
        let c2: Color? = colors.contains(c2raw) ? color(c2raw) : nil
        return QuizSummary(title: title, category: e.string("category"),
                           color: c1, color2: c2, symbol: e.string("symbol"))
    }

    static let hints: [String: String] = [
        "id": "unique id",
        "title": "shown on the card",
        "file": "quiz file in this folder",
        "category": "category",
        "color": "card color",
        "color2": "second color",
        "symbol": "card symbol"
    ]
}

// MARK: - Editor model

struct QuizEntry: Identifiable {
    let id = UUID()
    var fields: [JSONPair]

    func string(_ key: String) -> String {
        if case .string(let s)? = fields.first(where: { $0.key == key })?.value { return s }
        return ""
    }
}

struct QuizFieldContext {
    var quizDir: URL
    var categories: [String]
    var takenIDs: Set<String>      // ids used by the OTHER quizzes
    var title: String
}

enum EditorMode { case visual, raw }

enum NewFieldType: String, CaseIterable, Identifiable {
    case text, number, toggle, list, color, symbol
    var id: String { rawValue }
    var label: String {
        switch self {
        case .text: "Text"
        case .number: "Number"
        case .toggle: "On / Off"
        case .list: "List"
        case .color: "Color"
        case .symbol: "Symbol"
        }
    }
    var defaultValue: JSONValue {
        switch self {
        case .text: .string("")
        case .number: .number("0")
        case .toggle: .bool(false)
        case .list: .array([])
        case .color: .string("blue")
        case .symbol: .string("book.fill")
        }
    }
}

@MainActor @Observable
final class QuizIndexEditorModel {
    let url: URL

    var entries: [QuizEntry] = []
    var selection: UUID?
    var mode: EditorMode = .visual
    var rawText = ""
    var error: String?
    var savedMessage: String?
    var compactEntries = false          // one quiz per line

    private var root: JSONValue = .null
    private var arrayKey: String?       // nil = the file itself is the list
    private var originalText = ""       // exactly what's on disk
    private var baselineCanonical = ""  // canonical form of what's on disk
    private var indent = "  "
    private var trailingNewline = true

    init(url: URL) { self.url = url }

    var selectedIndex: Int? { entries.firstIndex { $0.id == selection } }

    private var entryLevel: Int { arrayKey == nil ? 1 : 2 }

    var hasChanges: Bool {
        switch mode {
        case .raw: rawText != originalText
        case .visual: serialize() != baselineCanonical
        }
    }

    // MARK: Load / save

    func load() {
        error = nil
        savedMessage = nil
        do {
            let text = try String(contentsOf: url, encoding: .utf8)
            originalText = text
            rawText = text
            indent = Self.detectIndent(text)
            trailingNewline = text.hasSuffix("\n")
            compactEntries = text.contains("{ \"")
            let parsed = try JSONParser.parse(text)
            try applyRoot(parsed)
            baselineCanonical = serialize()
            mode = .visual
        } catch {
            self.error = error.localizedDescription
            mode = .raw
        }
    }

    func setMode(_ new: EditorMode) {
        guard new != mode else { return }
        switch new {
        case .raw:
            rawText = serialize() != baselineCanonical ? serialize() : originalText
            mode = .raw
        case .visual:
            do {
                try applyRoot(try JSONParser.parse(rawText))
                error = nil
                mode = .visual
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    @discardableResult
    func save() -> Bool {
        do {
            let text: String
            if mode == .raw {
                _ = try JSONParser.parse(rawText)
                text = rawText
            } else {
                try validate()
                text = serialize()
            }
            try text.write(to: url, atomically: true, encoding: .utf8)
            originalText = text

            if mode == .visual {
                baselineCanonical = serialize()
            } else if let parsed = try? JSONParser.parse(text), (try? applyRoot(parsed)) != nil {
                baselineCanonical = serialize()
            }

            error = nil
            savedMessage = "Saved"
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    private func validate() throws {
        var seen = Set<String>()
        for (i, e) in entries.enumerated() {
            for f in e.fields {
                if case .number(let n) = f.value, Double(n) == nil {
                    throw JSONParseError(message: "“\(f.key)” in quiz \(i + 1) isn't a valid number.")
                }
            }
            if case .string(let id)? = e.fields.first(where: { $0.key == "id" })?.value {
                if id.trimmed.isEmpty {
                    throw JSONParseError(message: "Quiz \(i + 1) has an empty id.")
                }
                if !seen.insert(id).inserted {
                    throw JSONParseError(message: "More than one quiz uses the id “\(id)”.")
                }
            }
        }
    }

    // MARK: JSON <-> entries

    private func applyRoot(_ v: JSONValue) throws {
        root = v
        switch v {
        case .array(let items):
            arrayKey = nil
            entries = try items.map(Self.entry(from:))
        case .object(let pairs):
            let hit = pairs.first { $0.key == "quizzes" && $0.value.isArrayOfObjects(allowEmpty: true) }
                ?? pairs.first { $0.value.isArrayOfObjects(allowEmpty: false) }
            guard let hit, case .array(let items) = hit.value else {
                throw JSONParseError(message: "Couldn't find a list of quizzes in this file. You can still edit it in the Raw JSON tab.")
            }
            arrayKey = hit.key
            entries = try items.map(Self.entry(from:))
        default:
            throw JSONParseError(message: "Expected the file to contain a list of quizzes. You can still edit it in the Raw JSON tab.")
        }
        selection = entries.first?.id
    }

    private static func entry(from v: JSONValue) throws -> QuizEntry {
        guard case .object(let pairs) = v else {
            throw JSONParseError(message: "Every item in the list must be an object. Use the Raw JSON tab for this file.")
        }
        return QuizEntry(fields: pairs)
    }

    private func buildRoot() -> JSONValue {
        let items = entries.map { JSONValue.object($0.fields) }
        switch root {
        case .array:
            return .array(items)
        case .object(var pairs):
            if let key = arrayKey, let idx = pairs.firstIndex(where: { $0.key == key }) {
                pairs[idx].value = .array(items)
            }
            return .object(pairs)
        default:
            return root
        }
    }

    private func serialize() -> String {
        JSONWriter.write(buildRoot(), indent: indent, inlineAt: compactEntries ? entryLevel : nil)
            + (trailingNewline ? "\n" : "")
    }

    private static func detectIndent(_ text: String) -> String {
        for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
            if line.hasPrefix("\t") { return "\t" }
            if line.hasPrefix(" ") {
                return String(repeating: " ", count: line.prefix { $0 == " " }.count)
            }
        }
        return "  "
    }

    // MARK: Editing

    private func numericIDs() -> [Int] {
        entries.compactMap { e in
            guard case .number(let n)? = e.fields.first(where: { $0.key.lowercased() == "id" })?.value else { return nil }
            return Int(n)
        }
    }

    private func existingStringIDs() -> Set<String> {
        Set(entries.compactMap { e in
            guard case .string(let s)? = e.fields.first(where: { $0.key.lowercased() == "id" })?.value else { return nil }
            return s
        })
    }

    private func uniqueID(_ base: String) -> String {
        let taken = existingStringIDs()
        var candidate = base
        var n = 2
        while taken.contains(candidate) { candidate = "\(base)_\(n)"; n += 1 }
        return candidate
    }

    private static func blank(_ pair: JSONPair, lastCategory: String) -> JSONValue {
        switch pair.key.lowercased() {
        case "title": return .string("New Quiz")
        case "category": return .string(lastCategory)
        case "color": return .string("blue")
        case "color2": return .string("teal")
        case "symbol": return .string("book.fill")
        case "file": return .string("")
        default: break
        }
        switch pair.value {
        case .string(let s):
            if QuizCatalog.isColorField(pair.key, s) { return .string("blue") }
            if QuizCatalog.isSymbolField(pair.key, s) { return .string("book.fill") }
            return .string("")
        case .number: return .number("0")
        case .bool: return .bool(false)
        case .array: return .array([])
        case .object: return .object([])
        case .null: return .null
        }
    }

    func addEntry() {
        let template = entries.last?.fields
            ?? ["id", "title", "file", "category", "color", "color2", "symbol"]
                .map { JSONPair(key: $0, value: .string("")) }
        let lastCategory = entries.last?.string("category") ?? ""
        var fields = template.map { JSONPair(key: $0.key, value: Self.blank($0, lastCategory: lastCategory)) }

        if let i = fields.firstIndex(where: { $0.key.lowercased() == "id" }) {
            switch template[i].value {
            case .number:
                fields[i].value = .number(String((numericIDs().max() ?? 0) + 1))
            case .string:
                fields[i].value = .string(uniqueID("new_quiz"))
            default: break
            }
        }

        let e = QuizEntry(fields: fields)
        entries.append(e)
        selection = e.id
    }

    func duplicateSelected() {
        guard let i = selectedIndex else { return }
        var fields = entries[i].fields.map { JSONPair(key: $0.key, value: $0.value) }

        if let idIdx = fields.firstIndex(where: { $0.key.lowercased() == "id" }) {
            switch fields[idIdx].value {
            case .number:
                fields[idIdx].value = .number(String((numericIDs().max() ?? 0) + 1))
            case .string(let s):
                fields[idIdx].value = .string(uniqueID(s + "_copy"))
            default: break
            }
        }
        if let tIdx = fields.firstIndex(where: { $0.key == "title" }), case .string(let t) = fields[tIdx].value {
            fields[tIdx].value = .string(t + " Copy")
        }

        let e = QuizEntry(fields: fields)
        entries.insert(e, at: i + 1)
        selection = e.id
    }

    func deleteSelected() {
        guard let i = selectedIndex else { return }
        entries.remove(at: i)
        selection = entries.isEmpty ? nil : entries[min(i, entries.count - 1)].id
    }

    func move(from: IndexSet, to: Int) {
        entries.move(fromOffsets: from, toOffset: to)
    }

    func moveSelected(by delta: Int) {
        guard let i = selectedIndex else { return }
        let j = i + delta
        guard entries.indices.contains(j) else { return }
        entries.swapAt(i, j)
    }

    func removeField(_ id: UUID) {
        guard let i = selectedIndex else { return }
        entries[i].fields.removeAll { $0.id == id }
    }

    func fields(for entryID: UUID) -> [JSONPair] {
        entries.first { $0.id == entryID }?.fields ?? []
    }

    func setFields(_ new: [JSONPair], for entryID: UUID) {
        if let i = entries.firstIndex(where: { $0.id == entryID }) { entries[i].fields = new }
    }

    func context(for entryID: UUID) -> QuizFieldContext {
        let others = entries.filter { $0.id != entryID }
        let categories = Array(Set(entries.map { $0.string("category") }.filter { !$0.isEmpty })).sorted()
        let title = entries.first { $0.id == entryID }?.string("title") ?? ""
        return QuizFieldContext(
            quizDir: url.deletingLastPathComponent(),
            categories: categories,
            takenIDs: Set(others.map { $0.string("id") }),
            title: title
        )
    }

    func addField(key: String, type: NewFieldType, toAll: Bool) {
        let k = key.trimmed
        guard !k.isEmpty else { return }

        func add(to i: Int) {
            guard !entries[i].fields.contains(where: { $0.key == k }) else { return }
            entries[i].fields.append(JSONPair(key: k, value: type.defaultValue))
        }

        if toAll {
            for i in entries.indices { add(to: i) }
        } else if let i = selectedIndex {
            add(to: i)
        }
    }
}

// MARK: - Small controls

struct SymbolImage: View {
    let name: String

    var body: some View {
        if NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil {
            Image(systemName: name)
        } else {
            Image(systemName: "questionmark.square.dashed").foregroundStyle(.secondary)
        }
    }
}

struct QuizPreview: View {
    let entry: QuizEntry

    var body: some View {
        let s = QuizCatalog.describe(entry)
        VStack(alignment: .leading, spacing: 6) {
            Text("Preview (approximate)")
                .font(.caption)
                .foregroundStyle(.secondary)

            ZStack(alignment: .bottomLeading) {
                RoundedRectangle(cornerRadius: 18)
                    .fill(LinearGradient(colors: [s.color, s.color2 ?? s.color],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))

                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        if !s.category.isEmpty {
                            Text(s.category.uppercased())
                                .font(.caption2.weight(.bold))
                                .opacity(0.85)
                        }
                        Text(s.title)
                            .font(.title3.weight(.semibold))
                            .lineLimit(2)
                    }
                    Spacer()
                    if !s.symbol.isEmpty {
                        SymbolImage(name: s.symbol)
                            .font(.system(size: 34))
                            .opacity(0.9)
                    }
                }
                .foregroundStyle(.white)
                .padding(16)
            }
            .frame(height: 110)
        }
    }
}

struct ColorField: View {
    @Binding var value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 26, maximum: 30), spacing: 12)],
                      alignment: .leading, spacing: 12) {
                ForEach(QuizCatalog.colors, id: \.self) { name in
                    Button { value = name } label: {
                        Circle()
                            .fill(QuizCatalog.color(name))
                            .frame(width: 24, height: 24)
                            .overlay(
                                Circle()
                                    .stroke(Color.primary, lineWidth: value == name ? 2 : 0)
                                    .padding(-4)
                            )
                    }
                    .buttonStyle(.plain)
                    .help(name)
                }
            }
            .padding(4)

            HStack(spacing: 8) {
                TextField("color", text: $value)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 160)
                if !QuizCatalog.colors.contains(value) {
                    Text("Not one of the app's colors")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
    }
}

struct SymbolField: View {
    @Binding var value: String
    @State private var showPicker = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                SymbolImage(name: value)
                    .font(.title2)
                    .frame(width: 42, height: 42)
                    .glassEffect(.regular, in: .rect(cornerRadius: 10))

                TextField("SF Symbol name", text: $value)
                    .textFieldStyle(.roundedBorder)

                Button("Choose…") { showPicker = true }
                    .buttonStyle(.glass)
                    .popover(isPresented: $showPicker, arrowEdge: .bottom) { picker }
            }
            if !QuizCatalog.symbolNames.contains(value) && !value.isEmpty {
                Text("Not in the app's symbol list")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
    }

    private var picker: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                section("Standard", QuizCatalog.symbols.filter { !$0.plusOnly })
                section("Shoquiz+ only", QuizCatalog.symbols.filter(\.plusOnly))
            }
            .padding(16)
        }
        .frame(width: 380, height: 360)
    }

    private func section(_ title: String, _ items: [QuizCatalog.Symbol]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 8)], spacing: 8) {
                ForEach(items, id: \.self) { s in
                    Button {
                        value = s.name
                        showPicker = false
                    } label: {
                        VStack(spacing: 4) {
                            SymbolImage(name: s.name).font(.title2)
                            Text(s.name)
                                .font(.system(size: 9))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(value == s.name ? Color.accentColor.opacity(0.25) : Color.primary.opacity(0.05),
                                    in: .rect(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct FileField: View {
    @Binding var value: String
    let dir: URL
    @State private var files: [String] = []

    private var missing: Bool {
        !value.isEmpty && !FileManager.default.fileExists(atPath: dir.appendingPathComponent(value).path)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                TextField("quiz file", text: $value)
                    .textFieldStyle(.roundedBorder)

                Menu {
                    ForEach(files, id: \.self) { f in
                        Button(f) { value = f }
                    }
                } label: {
                    Label("Choose…", systemImage: "doc")
                }
                .menuStyle(.button)
                .buttonStyle(.glass)
                .fixedSize()
                .disabled(files.isEmpty)
            }

            if value.isEmpty {
                Text("Choose a quiz file")
                    .font(.caption).foregroundStyle(.orange)
            } else if missing {
                Text("“\(value)” isn't in public/quizzes")
                    .font(.caption).foregroundStyle(.orange)
            }
        }
        .onAppear {
            files = ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [])
                .filter { $0.hasSuffix(".shoquizn") }
                .sorted()
        }
    }
}

struct ChoiceField: View {
    @Binding var value: String
    let options: [String]

    var body: some View {
        HStack(spacing: 8) {
            TextField("category", text: $value)
                .textFieldStyle(.roundedBorder)

            Menu {
                ForEach(options, id: \.self) { o in
                    Button(o) { value = o }
                }
            } label: {
                Label("Existing…", systemImage: "list.bullet")
            }
            .menuStyle(.button)
            .buttonStyle(.glass)
            .fixedSize()
            .disabled(options.isEmpty)
        }
    }
}

struct IDField: View {
    @Binding var value: String
    let taken: Set<String>
    let title: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                TextField("id", text: $value)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))

                Button("From Title") { value = uniqueSlug() }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                    .disabled(title.trimmed.isEmpty)
            }
            if value.trimmed.isEmpty {
                Text("An id is required").font(.caption).foregroundStyle(.red)
            } else if taken.contains(value) {
                Text("Another quiz already uses this id").font(.caption).foregroundStyle(.red)
            }
        }
    }

    private func uniqueSlug() -> String {
        let raw = QuizCatalog.slug(title)
        let base = raw.isEmpty ? "quiz" : raw
        var candidate = base
        var n = 2
        while taken.contains(candidate) { candidate = "\(base)_\(n)"; n += 1 }
        return candidate
    }
}

struct RawJSONField: View {
    @Binding var value: JSONValue
    @State private var text = ""
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextEditor(text: $text)
                .font(.system(size: 12, design: .monospaced))
                .scrollContentBackground(.hidden)
                .autocorrectionDisabled()
                .padding(6)
                .frame(height: 90)
                .background(.black.opacity(0.08), in: .rect(cornerRadius: 8))
            if let problem {
                Text(problem).font(.caption).foregroundStyle(.red)
            }
        }
        .onAppear { text = JSONWriter.write(value) }
        .onChange(of: text) {
            do {
                value = try JSONParser.parse(text)
                problem = nil
            } catch {
                problem = error.localizedDescription
            }
        }
    }
}

// MARK: - One field of a quiz

struct FieldEditor: View {
    private enum Kind { case text, color, symbol, number, bool, null, json, file, choice, id }

    @Binding var pair: JSONPair
    let context: QuizFieldContext
    let onDelete: () -> Void
    @State private var kind: Kind

    init(pair: Binding<JSONPair>, context: QuizFieldContext, onDelete: @escaping () -> Void) {
        _pair = pair
        self.context = context
        self.onDelete = onDelete
        _kind = State(initialValue: Self.detect(pair.wrappedValue))
    }

    // Decided once, so a field doesn't change type while you type in it.
    private static func detect(_ p: JSONPair) -> Kind {
        let key = p.key.lowercased()
        switch p.value {
        case .string(let s):
            if key == "file" { return .file }
            if key == "category" { return .choice }
            if key == "id" { return .id }
            if QuizCatalog.isColorField(p.key, s) { return .color }
            if QuizCatalog.isSymbolField(p.key, s) { return .symbol }
            return .text
        case .number: return .number
        case .bool: return .bool
        case .null: return .null
        case .array, .object: return .json
        }
    }

    private var stringBinding: Binding<String> {
        Binding(
            get: { if case .string(let s) = pair.value { return s } else { return "" } },
            set: { pair.value = .string($0) }
        )
    }

    private var numberBinding: Binding<String> {
        Binding(
            get: { if case .number(let n) = pair.value { return n } else { return "" } },
            set: { pair.value = .number($0) }
        )
    }

    private var boolBinding: Binding<Bool> {
        Binding(
            get: { if case .bool(let b) = pair.value { return b } else { return false } },
            set: { pair.value = .bool($0) }
        )
    }

    private var jsonBinding: Binding<JSONValue> {
        Binding(get: { pair.value }, set: { pair.value = $0 })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(pair.key)
                    .font(.system(.caption, design: .monospaced).weight(.semibold))
                    .foregroundStyle(.secondary)
                if let hint = QuizCatalog.hints[pair.key.lowercased()] {
                    Text("· \(hint)")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                Spacer()
                Button(action: onDelete) {
                    Image(systemName: "minus.circle")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Remove this field")
            }
            control
        }
    }

    @ViewBuilder
    private var control: some View {
        switch kind {
        case .text:
            TextField("", text: stringBinding, axis: .vertical)
                .lineLimit(1...6)
                .textFieldStyle(.roundedBorder)
        case .color:
            ColorField(value: stringBinding)
        case .symbol:
            SymbolField(value: stringBinding)
        case .file:
            FileField(value: stringBinding, dir: context.quizDir)
        case .choice:
            ChoiceField(value: stringBinding, options: context.categories)
        case .id:
            IDField(value: stringBinding, taken: context.takenIDs, title: context.title)
        case .number:
            let n = numberBinding.wrappedValue
            TextField("", text: numberBinding)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 180)
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Double(n) == nil ? Color.red : Color.clear, lineWidth: 1)
                )
        case .bool:
            Toggle("", isOn: boolBinding).labelsHidden()
        case .null:
            HStack {
                Text("null").foregroundStyle(.secondary)
                Button("Set Text") {
                    pair.value = .string("")
                    kind = .text
                }
                .buttonStyle(.glass)
                .controlSize(.small)
            }
        case .json:
            RawJSONField(value: jsonBinding)
        }
    }
}

// MARK: - The editor sheet

struct QuizIndexEditorView: View {
    let url: URL
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var editor: QuizIndexEditorModel
    @State private var confirmDelete = false
    @State private var confirmClose = false
    @State private var showAddField = false
    @State private var newKey = ""
    @State private var newType: NewFieldType = .text
    @State private var addToAll = false

    init(url: URL, onSaved: @escaping () -> Void) {
        self.url = url
        self.onSaved = onSaved
        _editor = State(initialValue: QuizIndexEditorModel(url: url))
    }

    var body: some View {
        VStack(spacing: 12) {
            header

            if let err = editor.error {
                Label(err, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassEffect(.regular.tint(.orange.opacity(0.15)), in: .rect(cornerRadius: 12))
            }

            if editor.mode == .visual {
                HStack(spacing: 12) {
                    listCard.frame(width: 300)
                    detailCard
                }
            } else {
                TextEditor(text: $editor.rawText)
                    .font(.system(size: 12, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .autocorrectionDisabled()
                    .padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .glassEffect(.regular, in: .rect(cornerRadius: 20))
            }
        }
        .padding(20)
        .frame(minWidth: 980, minHeight: 680)
        .onAppear { editor.load() }
        .confirmationDialog("Delete this quiz?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) { editor.deleteSelected() }
        }
        .confirmationDialog("Discard your unsaved changes?", isPresented: $confirmClose) {
            Button("Discard Changes", role: .destructive) { dismiss() }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Quiz Index").font(.title2.weight(.semibold))
                Text("public/quizzes/index.json")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if editor.mode == .visual {
                Toggle("One line per quiz", isOn: $editor.compactEntries)
                    .toggleStyle(.checkbox)
                    .font(.callout)
            }

            GlassPicker(
                selection: Binding(get: { editor.mode }, set: { editor.setMode($0) }),
                items: [(EditorMode.visual, "Visual"), (EditorMode.raw, "Raw JSON")]
            )
            .frame(width: 220)

            if editor.hasChanges {
                Label("Unsaved", systemImage: "circle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            } else if let msg = editor.savedMessage {
                Label(msg, systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
            }

            Button("Revert") { editor.load() }
                .buttonStyle(.glass)
                .disabled(!editor.hasChanges)

            Button("Save") {
                if editor.save() { onSaved() }
            }
            .buttonStyle(.glassProminent)
            .keyboardShortcut("s", modifiers: .command)
            .disabled(!editor.hasChanges)

            Button("Close") {
                if editor.hasChanges { confirmClose = true } else { dismiss() }
            }
            .buttonStyle(.glass)
        }
    }

    // MARK: List of quizzes

    private var listCard: some View {
        VStack(spacing: 0) {
            Text("\(editor.entries.count) quiz\(editor.entries.count == 1 ? "" : "zes")")
                .font(.callout.weight(.medium))
                .padding(10)
            Divider()

            List(selection: $editor.selection) {
                ForEach(editor.entries) { e in
                    row(e).tag(e.id)
                }
                .onMove { editor.move(from: $0, to: $1) }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)

            Divider()
            HStack(spacing: 6) {
                Button { editor.addEntry() } label: { Image(systemName: "plus") }
                    .help("Add a quiz")
                Button { editor.duplicateSelected() } label: { Image(systemName: "plus.square.on.square") }
                    .help("Duplicate")
                    .disabled(editor.selectedIndex == nil)
                Button { editor.moveSelected(by: -1) } label: { Image(systemName: "arrow.up") }
                    .help("Move up")
                    .disabled(editor.selectedIndex == nil)
                Button { editor.moveSelected(by: 1) } label: { Image(systemName: "arrow.down") }
                    .help("Move down")
                    .disabled(editor.selectedIndex == nil)
                Spacer()
                Button(role: .destructive) { confirmDelete = true } label: { Image(systemName: "trash") }
                    .help("Delete")
                    .disabled(editor.selectedIndex == nil)
            }
            .buttonStyle(.glass)
            .controlSize(.small)
            .padding(10)
        }
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
    }

    private func row(_ e: QuizEntry) -> some View {
        let s = QuizCatalog.describe(e)
        return HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(LinearGradient(colors: [s.color, s.color2 ?? s.color],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                if !s.symbol.isEmpty {
                    SymbolImage(name: s.symbol)
                        .font(.callout)
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1) {
                Text(s.title).lineLimit(1)
                if !s.category.isEmpty {
                    Text(s.category)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, 2)
    }

    // MARK: Fields of the selected quiz

    private func fieldsBinding(_ id: UUID) -> Binding<[JSONPair]> {
        Binding(
            get: { editor.fields(for: id) },
            set: { editor.setFields($0, for: id) }
        )
    }

    private var detailCard: some View {
        Group {
            if let idx = editor.selectedIndex {
                let id = editor.entries[idx].id
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        QuizPreview(entry: editor.entries[idx])

                        ForEach(fieldsBinding(id)) { $pair in
                            FieldEditor(pair: $pair, context: editor.context(for: id)) {
                                editor.removeField(pair.id)
                            }
                        }

                        Button { showAddField = true } label: {
                            Label("Add Field", systemImage: "plus")
                        }
                        .buttonStyle(.glass)
                        .popover(isPresented: $showAddField, arrowEdge: .bottom) { addFieldPopover }
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .id(id)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "list.bullet.rectangle")
                        .font(.system(size: 40))
                        .foregroundStyle(.secondary)
                    Text("Select or add a quiz").foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
    }

    private var addFieldPopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Add field").font(.headline)
            TextField("Key (e.g. subtitle)", text: $newKey)
                .textFieldStyle(.roundedBorder)
            Picker("Type", selection: $newType) {
                ForEach(NewFieldType.allCases) { Text($0.label).tag($0) }
            }
            Toggle("Add to every quiz", isOn: $addToAll).toggleStyle(.checkbox)
            HStack {
                Spacer()
                Button("Add") {
                    editor.addField(key: newKey, type: newType, toAll: addToAll)
                    newKey = ""
                    showAddField = false
                }
                .buttonStyle(.glassProminent)
                .disabled(newKey.trimmed.isEmpty)
            }
        }
        .padding(16)
        .frame(width: 300)
    }
}
