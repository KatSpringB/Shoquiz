//
//  DiffLine.swift
//  Git-Y
//
//  Created by kat on 11/26/26.
//


import SwiftUI
import AppKit

// MARK: - Models

struct DiffLine: Identifiable {
    enum Kind { case context, add, del, hunk, note }
    let id: Int
    let kind: Kind
    let oldNo: Int?
    let newNo: Int?
    let text: String
}

struct FileDiff: Identifiable {
    var id: String
    var path: String
    var oldPath: String?
    var status: String          // A M D R
    var added = 0
    var removed = 0
    var isBinary = false
    var truncated = false
    var lines: [DiffLine] = []

    var ext: String { (path as NSString).pathExtension.lowercased() }
}

// MARK: - Parser (unified diff -> files with line numbers)

enum DiffParser {
    static let maxLinesPerFile = 4000

    static func parse(_ text: String) -> [FileDiff] {
        var files: [FileDiff] = []
        var cur: FileDiff?
        var inHeader = false
        var inHunk = false
        var oldNo = 0
        var newNo = 0

        var rows = text.components(separatedBy: "\n")
        if rows.last == "" { rows.removeLast() }

        func flush() {
            if let c = cur { files.append(c) }
            cur = nil
        }

        func emit(_ kind: DiffLine.Kind, _ o: Int?, _ n: Int?, _ t: String) {
            guard cur != nil else { return }
            if cur!.lines.count >= maxLinesPerFile { cur!.truncated = true; return }
            let id = cur!.lines.count
            cur!.lines.append(DiffLine(id: id, kind: kind, oldNo: o, newNo: n, text: t))
        }

        for line in rows {
            if line.hasPrefix("diff --git ") {
                flush()
                let p = headerPath(line)
                cur = FileDiff(id: p, path: p, status: "M")
                inHeader = true
                inHunk = false
                continue
            }
            if cur == nil { continue }

            if inHeader {
                if line.hasPrefix("@@") {
                    inHeader = false
                } else {
                    if line.hasPrefix("new file mode") {
                        cur!.status = "A"
                    } else if line.hasPrefix("deleted file mode") {
                        cur!.status = "D"
                    } else if line.hasPrefix("rename from ") {
                        cur!.oldPath = unquote(String(line.dropFirst(12)))
                        cur!.status = "R"
                    } else if line.hasPrefix("rename to ") {
                        let p = unquote(String(line.dropFirst(10)))
                        cur!.path = p
                        cur!.id = p
                    } else if line.hasPrefix("--- ") {
                        let p = cleanHeaderPath(String(line.dropFirst(4)))
                        if p != "/dev/null", cur!.status == "D" { cur!.path = p; cur!.id = p }
                    } else if line.hasPrefix("+++ ") {
                        let p = cleanHeaderPath(String(line.dropFirst(4)))
                        if p != "/dev/null", cur!.status != "R" { cur!.path = p; cur!.id = p }
                    } else if line.hasPrefix("Binary files ") || line.hasPrefix("GIT binary patch") {
                        cur!.isBinary = true
                    }
                    continue
                }
            }

            if line.hasPrefix("@@") {
                if let (o, n) = hunkStarts(line) { oldNo = o; newNo = n }
                inHunk = true
                emit(.hunk, nil, nil, line)
                continue
            }
            guard inHunk else { continue }

            switch line.first {
            case "+":
                cur!.added += 1
                emit(.add, nil, newNo, String(line.dropFirst()))
                newNo += 1
            case "-":
                cur!.removed += 1
                emit(.del, oldNo, nil, String(line.dropFirst()))
                oldNo += 1
            case "\\":
                emit(.note, nil, nil, line)
            default:
                emit(.context, oldNo, newNo, line.isEmpty ? "" : String(line.dropFirst()))
                oldNo += 1
                newNo += 1
            }
        }
        flush()
        return files
    }

    private static func hunkStarts(_ line: String) -> (Int, Int)? {
        let parts = line.split(separator: " ")
        guard parts.count >= 3, parts[1].hasPrefix("-"), parts[2].hasPrefix("+") else { return nil }
        func start(_ s: Substring) -> Int {
            Int(s.dropFirst().split(separator: ",").first ?? "0") ?? 0
        }
        return (start(parts[1]), start(parts[2]))
    }

    private static func headerPath(_ line: String) -> String {
        let rest = String(line.dropFirst("diff --git ".count))
        if let r = rest.range(of: " b/", options: .backwards) {
            return String(rest[r.upperBound...])
        }
        return rest
    }

    private static func unquote(_ s: String) -> String {
        guard s.count >= 2, s.hasPrefix("\""), s.hasSuffix("\"") else { return s }
        return String(s.dropFirst().dropLast())
            .replacingOccurrences(of: "\\\"", with: "\"")
            .replacingOccurrences(of: "\\\\", with: "\\")
    }

    private static func cleanHeaderPath(_ raw: String) -> String {
        var p = raw
        if p.hasSuffix("\t") { p.removeLast() }
        if p == "/dev/null" { return p }
        p = unquote(p)
        if p.hasPrefix("a/") || p.hasPrefix("b/") { p = String(p.dropFirst(2)) }
        return p
    }
}

// MARK: - Light syntax coloring

enum Syntax {
    static let codeExts: Set<String> = [
        "swift", "m", "mm", "h", "c", "cc", "cpp", "hpp", "js", "ts", "jsx", "tsx", "java", "kt", "go", "rs"
    ]

    static let keywords = "func|let|var|if|else|guard|return|struct|class|enum|extension|protocol|import|private|public|internal|fileprivate|static|final|init|self|Self|nil|true|false|switch|case|default|for|in|while|do|try|catch|throw|throws|async|await|some|any|where|override|lazy|weak|unowned|typealias|break|continue|const|void|int|new|this"

    static let stringRegex = try! NSRegularExpression(pattern: "\"(?:[^\"\\\\]|\\\\.)*\"")
    static let commentRegex = try! NSRegularExpression(pattern: "//.*$")
    static let keywordRegex = try! NSRegularExpression(pattern: "\\b(?:\(keywords))\\b|@\\w+")

    static func highlight(_ text: String, ext: String) -> AttributedString {
        var attr = AttributedString(text)
        guard !text.isEmpty, text.count < 400 else { return attr }
        let isCode = codeExts.contains(ext)
        let full = NSRange(location: 0, length: (text as NSString).length)

        func paint(_ re: NSRegularExpression, _ color: Color) {
            for m in re.matches(in: text, range: full) {
                guard let sr = Range(m.range, in: text) else { continue }
                let lo = text.distance(from: text.startIndex, to: sr.lowerBound)
                let n = text.distance(from: sr.lowerBound, to: sr.upperBound)
                let a = attr.index(attr.startIndex, offsetByCharacters: lo)
                let b = attr.index(a, offsetByCharacters: n)
                attr[a..<b].foregroundColor = color
            }
        }

        if isCode { paint(keywordRegex, .pink) }
        paint(stringRegex, .orange)
        if isCode { paint(commentRegex, Color.secondary) }
        return attr
    }
}

// MARK: - Small shared views

struct Avatar: View {
    var size: CGFloat = 20

    var body: some View {
        Group {
            if NSImage(named: "ProfilePicture") != nil {
                Image("ProfilePicture")
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
    }
}

struct StatusBadge: View {
    let code: String

    private var color: Color {
        switch code {
        case "A", "?": .green
        case "D": .red
        case "R": .blue
        default: .orange
        }
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3).stroke(color, lineWidth: 1.4)
            switch code {
            case "A", "?":
                Image(systemName: "plus").font(.system(size: 8, weight: .heavy))
            case "D":
                Image(systemName: "minus").font(.system(size: 8, weight: .heavy))
            case "R":
                Image(systemName: "arrow.right").font(.system(size: 8, weight: .heavy))
            default:
                Circle().frame(width: 4.5, height: 4.5)
            }
        }
        .foregroundStyle(color)
        .frame(width: 14, height: 14)
    }
}

struct PathLabel: View {
    let path: String

    var body: some View {
        let ns = path as NSString
        let folder = ns.deletingLastPathComponent
        HStack(spacing: 0) {
            if !folder.isEmpty {
                Text(folder + "/")
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Text(ns.lastPathComponent)
                .lineLimit(1)
                .truncationMode(.middle)
                .layoutPriority(1)
        }
    }
}

struct CommitGlyph: View {
    var body: some View {
        HStack(spacing: 0) {
            Capsule().fill(Color.secondary).frame(width: 4, height: 1.5)
            Circle().stroke(Color.secondary, lineWidth: 1.5).frame(width: 8, height: 8)
            Capsule().fill(Color.secondary).frame(width: 4, height: 1.5)
        }
    }
}

// MARK: - Diff view

struct FileDiffView: View {
    let file: FileDiff?

    var body: some View {
        VStack(spacing: 0) {
            if let file {
                HStack(spacing: 8) {
                    PathLabel(path: file.path).font(.callout)
                    Spacer(minLength: 8)
                    StatusBadge(code: file.status)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                Divider()
                content(file)
            } else {
                Text("Nothing to show")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    @ViewBuilder
    private func content(_ f: FileDiff) -> some View {
        if f.isBinary {
            message("Binary file not shown")
        } else if f.lines.isEmpty {
            message(f.status == "A" ? "Empty file"
                    : f.status == "R" ? "File renamed without changes"
                    : "No changes to display")
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(f.lines) { line in
                        DiffRow(line: line, ext: f.ext)
                    }
                    if f.truncated {
                        Text("Diff truncated. Showing the first \(DiffParser.maxLinesPerFile) lines.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(12)
                    }
                }
            }
            .id(f.id)
        }
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct DiffRow: View {
    let line: DiffLine
    let ext: String

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            gutter(line.oldNo)
            gutter(line.newNo)

            Text(sign)
                .foregroundStyle(.secondary)
                .frame(width: 20)

            Text(content)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 12)
        }
        .font(.system(size: 12, design: .monospaced))
        .background(rowColor)
    }

    private var sign: String {
        switch line.kind {
        case .add: "+"
        case .del: "-"
        default: " "
        }
    }

    private var content: AttributedString {
        switch line.kind {
        case .hunk, .note:
            var a = AttributedString(line.text)
            a.foregroundColor = Color.secondary
            return a
        default:
            return line.text.isEmpty ? AttributedString(" ") : Syntax.highlight(line.text, ext: ext)
        }
    }

    private func gutter(_ n: Int?) -> some View {
        Text(n.map(String.init) ?? "")
            .foregroundStyle(.secondary)
            .padding(.trailing, 8)
            .frame(width: 46, alignment: .trailing)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(gutterColor)
    }

    private var rowColor: Color {
        switch line.kind {
        case .add: .green.opacity(0.16)
        case .del: .red.opacity(0.16)
        case .hunk: .primary.opacity(0.06)
        default: .clear
        }
    }

    private var gutterColor: Color {
        switch line.kind {
        case .add: .green.opacity(0.30)
        case .del: .red.opacity(0.30)
        case .hunk: .primary.opacity(0.06)
        default: .primary.opacity(0.04)
        }
    }
}
