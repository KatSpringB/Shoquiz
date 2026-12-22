//
//  Converter.swift
//  Converter
//
//  Created by kat on 9/28/26.
//


import Foundation
import SQLite3
import CryptoKit

// MARK: - Engine

enum Converter {
    static func detect(_ url: URL) -> ConvFormat? {
        switch url.pathExtension.lowercased() {
        case "shoquizn", "shoquiz", "json": return .shoquiz
        case "xlsx": return .kahoot
        case "csv": return .blooket
        case "apkg": return .anki
        default: return nil
        }
    }

    static func decode(_ data: Data, as f: ConvFormat, name: String, opts: ConvOptions) throws -> (CQuiz, [String]) {
        switch f {
        case .shoquiz: return try ShoquizCodec.decode(data, name: name)
        case .anki: return try AnkiCodec.decode(data, title: name, opts: opts)
        case .kahoot: return try Table.quiz(from: try XLSX.read(data), qPrefix: "question", title: name, opts: opts)
        case .blooket:
            let text = String(decoding: data, as: UTF8.self)
            return try Table.quiz(from: CSV.parse(text), qPrefix: "question text", title: name, opts: opts)
        }
    }

    static func encode(_ quiz: CQuiz, to f: ConvFormat) throws -> (Data, [String]) {
        switch f {
        case .shoquiz: return try ShoquizCodec.encode(quiz)
        case .anki: return try AnkiCodec.encode(quiz)
        case .kahoot: return KahootCodec.encode(quiz)
        case .blooket: return BlooketCodec.encode(quiz)
        }
    }

    static func shuffled(_ quiz: CQuiz) -> CQuiz {
        var q = quiz
        q.questions = quiz.questions.map { qu in
            let order = Array(qu.answers.indices).shuffled()
            var r = qu
            r.answers = order.map { qu.answers[$0] }
            r.correct = qu.correct.compactMap { order.firstIndex(of: $0) }.sorted()
            return r
        }
        return q
    }

    /// Trim a question to at most n answers, always keeping the correct ones.
    static func fit(_ q: CQuestion, n: Int, label: String, warn: inout [String]) -> CQuestion {
        guard q.answers.count > n else { return q }
        var keep = Set(q.correct.prefix(n))
        for i in q.answers.indices where keep.count < n && !keep.contains(i) { keep.insert(i) }
        let idx = keep.sorted()
        var r = q
        r.answers = idx.map { q.answers[$0] }
        r.correct = q.correct.compactMap { idx.firstIndex(of: $0) }
        warn.append("\(label): trimmed to \(n) answers (some wrong answers dropped).")
        return r
    }
}

// MARK: - Shared reader for Kahoot / Blooket style tables

enum Table {
    static func quiz(from rows: [[String]], qPrefix: String, title: String, opts: ConvOptions) throws -> (CQuiz, [String]) {
        func norm(_ s: String) -> String { s.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) }
        guard let h = rows.firstIndex(where: { row in
            let n = row.map(norm)
            return n.contains { $0.hasPrefix(qPrefix) } && n.contains { $0.hasPrefix("answer 1") }
        }) else { throw ConvError("Couldn't find the header row. Is this a Kahoot/Blooket template?") }

        let head = rows[h].map(norm)
        func col(_ p: String) -> Int? { head.firstIndex { $0.hasPrefix(p) } }
        guard let qc = col(qPrefix), let a1 = col("answer 1"), let a2 = col("answer 2") else {
            throw ConvError("Missing question or answer columns.")
        }
        let answerCols: [Int?] = [a1, a2, col("answer 3"), col("answer 4")]
        let timeCol = col("time"), corrCol = col("correct")

        var qs: [CQuestion] = []
        var warn: [String] = []
        for r in rows[(h + 1)...] {
            func cell(_ c: Int?) -> String {
                guard let c = c, c < r.count else { return "" }
                return r[c].trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let text = cell(qc)
            if text.isEmpty { continue }

            let present = answerCols.map(cell).enumerated().filter { !$0.element.isEmpty }
            let answers = present.map { $0.element }
            let raw = cell(corrCol).replacingOccurrences(of: ".0", with: "")
            var corr: [Int] = []
            for k in raw.split(whereSeparator: { !$0.isNumber }).compactMap({ Int($0) }) {
                if let idx = present.firstIndex(where: { $0.offset == k - 1 }) { corr.append(idx) }
            }
            if corr.isEmpty {
                warn.append("Question \(qs.count + 1): no correct answer found, defaulted to answer 1.")
                corr = [0]
            }
            let t = Int(Double(cell(timeCol)) ?? Double(opts.defaultTime))
            qs.append(CQuestion(text: text, answers: answers, correct: corr, timeLimit: t))
        }
        guard !qs.isEmpty else { throw ConvError("No questions found in this file.") }
        return (CQuiz(title: title, questions: qs), warn)
    }
}

// MARK: - Kahoot (.xlsx)

enum KahootCodec {
    static let times = [5, 10, 20, 30, 60, 90, 120, 240]

    static func encode(_ quiz: CQuiz) -> (Data, [String]) {
        var warn: [String] = []
        var rows: [[XLSX.Cell]] = [[.text("Created with Shoquiz")]]
        while rows.count < 7 { rows.append([]) }
        rows.append([
            .text(""), .text("Question - max 95 characters"),
            .text("Answer 1 - max 60 characters"), .text("Answer 2 - max 60 characters"),
            .text("Answer 3 - max 60 characters"), .text("Answer 4 - max 60 characters"),
            .text("Time limit (sec) – 5, 10, 20, 30, 60, 90, 120, 240 secs"),
            .text("Correct answer(s) – choose at least one")
        ])
        for (i, original) in quiz.questions.enumerated() {
            let label = "Q\(i + 1)"
            let q = Converter.fit(original, n: 4, label: label, warn: &warn)
            if q.answers.count < 2 { warn.append("\(label): Kahoot needs at least 2 answers.") }
            if q.text.count > 95 || q.answers.contains(where: { $0.count > 60 }) {
                warn.append("\(label): text was shortened to Kahoot's character limits.")
            }
            let time = times.first(where: { $0 >= q.timeLimit }) ?? 240
            var row: [XLSX.Cell] = [.num(i + 1), .text(q.text.clipped(95))]
            for k in 0..<4 { row.append(.text(k < q.answers.count ? q.answers[k].clipped(60) : "")) }
            row.append(.num(time))
            let c = q.correct.sorted().map { String($0 + 1) }
            row.append(c.count == 1 ? .num(Int(c[0]) ?? 1) : .text(c.joined(separator: ",")))
            rows.append(row)
        }
        return (XLSX.write(rows), warn)
    }
}

// MARK: - Blooket (.csv)

enum BlooketCodec {
    static func encode(_ quiz: CQuiz) -> (Data, [String]) {
        var warn: [String] = []
        var lines = ["\"Blooket\nImport Template\",,,,,,,",
                     "Question #,Question Text,Answer 1,Answer 2,Answer 3 (Optional),Answer 4 (Optional),Time Limit (sec),Correct Answer(s)"]
        for (i, original) in quiz.questions.enumerated() {
            let label = "Q\(i + 1)"
            let q = Converter.fit(original, n: 4, label: label, warn: &warn)
            if q.answers.count < 2 { warn.append("\(label): Blooket needs at least 2 answers.") }
            var f = [String(i + 1), q.text]
            for k in 0..<4 { f.append(k < q.answers.count ? q.answers[k] : "") }
            f.append(String(min(max(q.timeLimit, 5), 300)))
            f.append(q.correct.sorted().map { String($0 + 1) }.joined(separator: ","))
            lines.append(f.map(CSV.esc).joined(separator: ","))
        }
        return (Data((lines.joined(separator: "\n") + "\n").utf8), warn)
    }
}

enum CSV {
    static func esc(_ s: String) -> String {
        let needs = s.contains { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" || $0 == "\r\n" }
        return needs ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s
    }
    static func parse(_ s: String) -> [[String]] {
        let chars = Array(s.replacingOccurrences(of: "\u{FEFF}", with: ""))
        var rows: [[String]] = [], row: [String] = [], field = ""
        var inQ = false, i = 0
        while i < chars.count {
            let c = chars[i]
            if inQ {
                if c == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" { field.append("\""); i += 1 } else { inQ = false }
                } else { field.append(c) }
            } else {
                switch c {
                case "\"": inQ = true
                case ",": row.append(field); field = ""
                case "\n", "\r\n", "\r": row.append(field); field = ""; rows.append(row); row = []
                default: field.append(c)
                }
            }
            i += 1
        }
        if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
        return rows
    }
}

// MARK: - XLSX (minimal reader/writer)

enum XLSX {
    enum Cell { case text(String), num(Int) }

    static func write(_ rows: [[Cell]]) -> Data {
        var strings: [String] = []
        var index: [String: Int] = [:]
        func si(_ s: String) -> Int {
            if let i = index[s] { return i }
            strings.append(s); index[s] = strings.count - 1
            return strings.count - 1
        }
        let cols = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        var sheet = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>"#
        for (r, row) in rows.enumerated() {
            sheet += "<row r=\"\(r + 1)\">"
            for (c, cell) in row.enumerated() {
                let ref = "\(cols[c])\(r + 1)"
                switch cell {
                case .text(let s):
                    if s.isEmpty { continue }
                    sheet += "<c r=\"\(ref)\" t=\"s\"><v>\(si(s))</v></c>"
                case .num(let n):
                    sheet += "<c r=\"\(ref)\"><v>\(n)</v></c>"
                }
            }
            sheet += "</row>"
        }
        sheet += "</sheetData></worksheet>"

        var sst = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" count="\#(strings.count)" uniqueCount="\#(strings.count)">"#
        for s in strings { sst += "<si><t xml:space=\"preserve\">\(s.htmlEscaped)</t></si>" }
        sst += "</sst>"

        let header = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?>"#
        let types = header + #"<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/sharedStrings.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml"/></Types>"#
        let rels = header + #"<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>"#
        let wb = header + #"<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="Sheet1" sheetId="1" r:id="rId1"/></sheets></workbook>"#
        let wbRels = header + #"<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/sharedStrings" Target="sharedStrings.xml"/></Relationships>"#

        return MiniZip.write([
            ("[Content_Types].xml", Data(types.utf8)),
            ("_rels/.rels", Data(rels.utf8)),
            ("xl/workbook.xml", Data(wb.utf8)),
            ("xl/_rels/workbook.xml.rels", Data(wbRels.utf8)),
            ("xl/worksheets/sheet1.xml", Data(sheet.utf8)),
            ("xl/sharedStrings.xml", Data(sst.utf8))
        ])
    }

    static func read(_ data: Data) throws -> [[String]] {
        let files = try MiniZip.read(data)
        var lookup: [String] = []
        if let ss = files["xl/sharedStrings.xml"] {
            let p = XLSXParser(sharedMode: true)
            let x = XMLParser(data: ss); x.delegate = p; x.parse()
            lookup = p.shared
        }
        guard let key = files.keys.filter({ $0.hasPrefix("xl/worksheets/sheet") && $0.hasSuffix(".xml") }).sorted().first,
              let sheet = files[key] else { throw ConvError("No sheet found in this spreadsheet.") }
        let p = XLSXParser(sharedMode: false, lookup: lookup)
        let x = XMLParser(data: sheet); x.delegate = p; x.parse()
        guard let maxR = p.cells.keys.max() else { return [] }
        return (1...maxR).map { r in
            let c = p.cells[r] ?? [:]
            let mc = c.keys.max() ?? -1
            return (0..<(mc + 1)).map { c[$0] ?? "" }
        }
    }
}

private final class XLSXParser: NSObject, XMLParserDelegate {
    let sharedMode: Bool
    var lookup: [String]
    var shared: [String] = []
    var cells: [Int: [Int: String]] = [:]
    private var buf = "", capturing = false, si = "", ref = "", type = "", val = ""

    init(sharedMode: Bool, lookup: [String] = []) { self.sharedMode = sharedMode; self.lookup = lookup }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        switch elementName {
        case "si": si = ""
        case "c": ref = attributeDict["r"] ?? ""; type = attributeDict["t"] ?? ""; val = ""
        case "t", "v": capturing = true; buf = ""
        default: break
        }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { if capturing { buf += string } }
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        switch elementName {
        case "t": capturing = false; if sharedMode { si += buf } else { val += buf }
        case "v": capturing = false; val = buf
        case "si": shared.append(si)
        case "c":
            var col = 0, row = 0
            for ch in ref.unicodeScalars {
                if ch.value >= 65 && ch.value <= 90 { col = col * 26 + Int(ch.value) - 64 }
                else if let d = Int(String(ch)) { row = row * 10 + d }
            }
            var text = val
            if type == "s" { text = Int(val).flatMap { $0 < lookup.count ? lookup[$0] : nil } ?? "" }
            if row > 0 && col > 0 { cells[row, default: [:]][col - 1] = text }
        default: break
        }
    }
}

// MARK: - Shoquiz native (.shoquizn, same JSON as QuizMakerView)

private struct NativeQuiz: Codable {
    var title: String?
    var questions: [String: NativeQuestion]
}

private struct NativeQuestion: Codable {
    var type: [String]
    var prompts: [String]?
    var answers: [String]?
    var checkanswers: [String]?
    var wronganswers: [String]?
    var start: [String]?
    var blank: [String]?
    var end: [String]?
    var refrence: [String]?
}

enum ShoquizCodec {
    static func decode(_ data: Data, name: String) throws -> (CQuiz, [String]) {
        let file: NativeQuiz
        do { file = try JSONDecoder().decode(NativeQuiz.self, from: data) }
        catch { throw ConvError("That doesn't look like a valid Shoquiz quiz file.") }

        var qs: [CQuestion] = []
        var flattened = 0
        for (key, q) in file.questions.sorted(by: { $0.key < $1.key }) {
            var prompt = q.prompts?.first ?? ""
            if prompt.isEmpty { prompt = key }

            if q.type.contains("blank") {
                let text = [q.start?.first ?? "", "_____", q.end?.first ?? ""]
                    .filter { !$0.isEmpty }.joined(separator: " ")
                qs.append(CQuestion(text: text, answers: [q.blank?.first ?? ""], correct: [0]))
                flattened += 1
            } else if q.type.contains("html") {
                qs.append(CQuestion(text: prompt, answers: [q.refrence?.first ?? ""], correct: [0]))
                flattened += 1
            } else if q.type.contains("explain") || q.type.contains("typed") {
                qs.append(CQuestion(text: prompt, answers: [q.answers?.first ?? ""], correct: [0]))
                if q.type.contains("explain") { flattened += 1 }
            } else {
                let wrongs = (q.wronganswers?.first ?? "").split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                qs.append(CQuestion(text: prompt, answers: [q.checkanswers?.first ?? ""] + wrongs, correct: [0]))
            }
        }
        guard !qs.isEmpty else { throw ConvError("No questions found in this file.") }

        var warn: [String] = []
        if flattened > 0 { warn.append("\(flattened) fill-in-the-blank, HTML or explanation questions were turned into plain typed-answer questions.") }
        let t = (file.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return (CQuiz(title: t.isEmpty ? name : t, questions: qs), warn)
    }

    static func encode(_ quiz: CQuiz) throws -> (Data, [String]) {
        var dict: [String: NativeQuestion] = [:]
        var warn: [String] = []
        var multi = 0, commas = 0, explanations = 0

        for (i, q) in quiz.questions.enumerated() {
            guard let first = q.correct.first, q.answers.indices.contains(first) else {
                warn.append("Q\(i + 1): no correct answer, skipped.")
                continue
            }
            if q.correct.count > 1 { multi += 1 }
            if !q.explanation.isEmpty { explanations += 1 }

            let prompt = q.text.trimmingCharacters(in: .whitespacesAndNewlines)
            let base = prompt.isEmpty ? "Question \(i + 1)" : prompt
            var key = base, n = 2
            while dict[key] != nil { key = "\(base) (\(n))"; n += 1 }

            let correct = q.answers[first]
            let wrongs = q.answers.enumerated().filter { $0.offset != first }.map { $0.element }

            if wrongs.isEmpty {
                dict[key] = NativeQuestion(type: ["typed"], prompts: [base], answers: [correct])
            } else {
                if wrongs.contains(where: { $0.contains(",") }) { commas += 1 }
                let joined = wrongs.map { $0.replacingOccurrences(of: ",", with: ";") }.joined(separator: ", ")
                dict[key] = NativeQuestion(type: ["2choice"], prompts: [base],
                                           checkanswers: [correct], wronganswers: [joined])
            }
        }
        if multi > 0 { warn.append("\(multi) questions had several correct answers; Shoquiz supports one, so only the first was kept.") }
        if commas > 0 { warn.append("Commas in wrong answers were replaced with semicolons, because .shoquizn splits wrong answers on commas.") }
        if explanations > 0 { warn.append("Explanations aren't stored in .shoquizn files.") }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        return (try encoder.encode(NativeQuiz(title: quiz.title, questions: dict)), warn)
    }
}

// MARK: - Envelope (used only to embed quiz data inside the playable website)

struct ShoquizEnvelope: Codable {
    var format = "shoquiz"
    var version = 1
    var quiz: CQuiz
}

enum EnvelopeCodec {
    static func json(_ q: CQuiz) throws -> String {
        let e = JSONEncoder()   // default escapes "/" as "\/", so "</script>" can't appear in the website
        e.outputFormatting = [.sortedKeys]
        return String(decoding: try e.encode(ShoquizEnvelope(quiz: q)), as: UTF8.self)
    }
    static func encode(_ q: CQuiz) throws -> Data { Data(try json(q).utf8) }
    static func decode(_ d: Data) throws -> (CQuiz, [String]) {
        do { return (try JSONDecoder().decode(ShoquizEnvelope.self, from: d).quiz, []) }
        catch { throw ConvError("That isn't a valid quiz page.") }
    }
}

// MARK: - Anki (.apkg)

enum AnkiCodec {
    private static let letters = Array("ABCDEFGH")

    static func encode(_ quiz: CQuiz) throws -> (Data, [String]) {
        let now = Int(Date().timeIntervalSince1970)
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).anki2")
        defer { try? FileManager.default.removeItem(at: tmp) }
        try writeDB(quiz, to: tmp, now: now)
        let db = try Data(contentsOf: tmp)
        let zip = MiniZip.write([("collection.anki2", db), ("media", Data("{}".utf8))])
        return (zip, ["Anki has no timers, so each question becomes a card with the options listed on the front."])
    }

    private static func writeDB(_ quiz: CQuiz, to url: URL, now: Int) throws {
        let modelId = now * 1000, deckId = now * 1000 + 1
        var db: OpaquePointer?
        guard sqlite3_open(url.path, &db) == SQLITE_OK else { throw ConvError("Couldn't create the Anki database.") }
        defer { sqlite3_close(db) }

        func run(_ sql: String) throws {
            var err: UnsafeMutablePointer<CChar>?
            if sqlite3_exec(db, sql, nil, nil, &err) != SQLITE_OK {
                let m = err.map { String(cString: $0) } ?? "SQLite error"
                sqlite3_free(err)
                throw ConvError(m)
            }
        }
        func s(_ x: String) -> String { "'" + x.replacingOccurrences(of: "'", with: "''") + "'" }
        func json(_ o: Any) -> String {
            String(decoding: (try? JSONSerialization.data(withJSONObject: o)) ?? Data(), as: UTF8.self)
        }

        try run("""
        CREATE TABLE col (id integer primary key, crt integer not null, mod integer not null, scm integer not null, ver integer not null, dty integer not null, usn integer not null, ls integer not null, conf text not null, models text not null, decks text not null, dconf text not null, tags text not null);
        CREATE TABLE notes (id integer primary key, guid text not null, mid integer not null, mod integer not null, usn integer not null, tags text not null, flds text not null, sfld integer not null, csum integer not null, flags integer not null, data text not null);
        CREATE TABLE cards (id integer primary key, nid integer not null, did integer not null, ord integer not null, mod integer not null, usn integer not null, type integer not null, queue integer not null, due integer not null, ivl integer not null, factor integer not null, reps integer not null, lapses integer not null, left integer not null, odue integer not null, odid integer not null, flags integer not null, data text not null);
        CREATE TABLE revlog (id integer primary key, cid integer not null, usn integer not null, ease integer not null, ivl integer not null, lastIvl integer not null, factor integer not null, time integer not null, type integer not null);
        CREATE TABLE graves (usn integer not null, type integer not null, oid integer not null);
        CREATE INDEX ix_notes_usn on notes (usn);
        CREATE INDEX ix_cards_usn on cards (usn);
        CREATE INDEX ix_revlog_usn on revlog (usn);
        CREATE INDEX ix_cards_nid on cards (nid);
        CREATE INDEX ix_cards_sched on cards (did, queue, due);
        CREATE INDEX ix_revlog_cid on revlog (cid);
        CREATE INDEX ix_notes_csum on notes (csum);
        """)

        func field(_ name: String, _ ord: Int) -> [String: Any] {
            ["name": name, "ord": ord, "sticky": false, "rtl": false, "font": "Arial", "size": 20, "media": [String]()]
        }
        let model: [String: Any] = [
            "id": modelId, "name": "Shoquiz Card", "type": 0, "mod": now, "usn": -1, "sortf": 0, "did": deckId,
            "tmpls": [[
                "name": "Card 1", "ord": 0, "qfmt": "{{Front}}",
                "afmt": "{{FrontSide}}<hr id=answer>{{Back}}", "bqfmt": "", "bafmt": "",
                "did": NSNull(), "bfont": "", "bsize": 0
            ] as [String: Any]],
            "flds": [field("Front", 0), field("Back", 1)],
            "css": ".card{font-family:arial;font-size:20px;text-align:center;color:black;background-color:white;}",
            "latexPre": "\\documentclass[12pt]{article}\n\\special{papersize=3in,5in}\n\\usepackage[utf8]{inputenc}\n\\usepackage{amssymb,amsmath}\n\\pagestyle{empty}\n\\setlength{\\parindent}{0in}\n\\begin{document}\n",
            "latexPost": "\\end{document}", "latexsvg": false,
            "req": [[0, "any", [0]] as [Any]], "tags": [String](), "vers": [String]()
        ]
        func deck(_ id: Int, _ name: String) -> [String: Any] {
            ["id": id, "name": name, "mtimeSecs": now, "usn": -1, "lrnToday": [0, 0], "revToday": [0, 0],
             "newToday": [0, 0], "timeToday": [0, 0], "collapsed": false, "browserCollapsed": false,
             "desc": "", "dyn": 0, "conf": 1, "extendNew": 10, "extendRev": 50]
        }
        let dconf: [String: Any] = ["1": [
            "id": 1, "name": "Default", "replayq": true, "timer": 0, "maxTaken": 60, "usn": 0, "mod": 0, "autoplay": true,
            "lapse": ["delays": [10], "mult": 0, "minInt": 1, "leechFails": 8, "leechAction": 0] as [String: Any],
            "rev": ["perDay": 100, "ease4": 1.3, "ivlFct": 1, "maxIvl": 36500, "bury": true, "minSpace": 1, "fuzz": 0.05] as [String: Any],
            "new": ["perDay": 20, "delays": [1, 10], "separate": true, "ints": [1, 4, 7], "initialFactor": 2500, "bury": true, "order": 1] as [String: Any]
        ] as [String: Any]]
        let conf: [String: Any] = [
            "activeDecks": [1], "curDeck": 1, "newSpread": 0, "collapseTime": 1200, "timeLim": 0, "estTimes": true,
            "dueCounts": true, "curModel": String(modelId), "nextPos": 1, "sortType": "noteFld",
            "sortBackwards": false, "addToCur": true
        ]
        let decks: [String: Any] = ["1": deck(1, "Default"), String(deckId): deck(deckId, quiz.title.isEmpty ? "Shoquiz" : quiz.title)]
        let models: [String: Any] = [String(modelId): model]

        try run("BEGIN")
        try run("INSERT INTO col VALUES(1,\(now - now % 86400),\(now * 1000),\(now * 1000),11,0,-1,0,\(s(json(conf))),\(s(json(models))),\(s(json(decks))),\(s(json(dconf))),'{}')")

        for (i, q) in quiz.questions.enumerated() {
            let id = now * 1000 + 10 + i
            var front = q.text.htmlEscaped.replacingOccurrences(of: "\n", with: "<br>")
            if q.answers.count > 1 {
                let opts = q.answers.enumerated().map { "\(letters[min($0.offset, 7)]). \($0.element.htmlEscaped)" }
                front += "<br><br>" + opts.joined(separator: "<br>")
            }
            var back = q.correct.sorted().filter { $0 < q.answers.count }.map { k -> String in
                q.answers.count > 1 ? "\(letters[min(k, 7)]). \(q.answers[k].htmlEscaped)" : q.answers[k].htmlEscaped
            }.joined(separator: "<br>")
            if !q.explanation.isEmpty { back += "<br><br><i>\(q.explanation.htmlEscaped)</i>" }

            let plainFront = front.strippedHTML
            let digest = Insecure.SHA1.hash(data: Data(plainFront.utf8))
            let h = Array(digest.prefix(4))
            let csum = Int(h[0]) << 24 | Int(h[1]) << 16 | Int(h[2]) << 8 | Int(h[3])
            let guid = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(10))
            let flds = front + "\u{1f}" + back

            try run("INSERT INTO notes VALUES(\(id),\(s(guid)),\(modelId),\(now),-1,'',\(s(flds)),\(s(plainFront)),\(csum),0,'')")
            try run("INSERT INTO cards VALUES(\(id),\(id),\(deckId),0,\(now),-1,0,0,\(i + 1),0,0,0,0,0,0,0,0,'')")
        }
        try run("COMMIT")
    }

    static func decode(_ data: Data, title: String, opts: ConvOptions) throws -> (CQuiz, [String]) {
        let files = try MiniZip.read(data)
        guard let dbData = files["collection.anki21"] ?? files["collection.anki2"] else {
            if files["collection.anki21b"] != nil {
                throw ConvError("This deck uses Anki's newest format. In Anki, export again and tick “Support older Anki versions”.")
            }
            throw ConvError("No Anki collection found in this .apkg.")
        }
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).db")
        try dbData.write(to: tmp)
        defer { try? FileManager.default.removeItem(at: tmp) }

        var db: OpaquePointer?
        guard sqlite3_open_v2(tmp.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { throw ConvError("Couldn't open the Anki database.") }
        defer { sqlite3_close(db) }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT flds FROM notes ORDER BY id", -1, &stmt, nil) == SQLITE_OK else {
            throw ConvError("Couldn't read notes from this Anki deck.")
        }
        defer { sqlite3_finalize(stmt) }

        var cards: [(String, String)] = []
        var warn: [String] = []
        var skippedCloze = 0
        var media = false
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let c = sqlite3_column_text(stmt, 0) else { continue }
            let flds = String(cString: c).components(separatedBy: "\u{1f}")
            guard flds.count >= 2 else { continue }
            if flds[0].contains("{{c") { skippedCloze += 1; continue }
            if flds.joined().contains("<img") || flds.joined().contains("[sound:") { media = true }
            cards.append((flds[0].strippedHTML, flds[1].strippedHTML))
        }

        var qs: [CQuestion] = []
        var flash: [(String, String)] = []
        for (f, b) in cards {
            if let q = parseChoice(f, b, time: opts.defaultTime) { qs.append(q) }
            else if !f.isEmpty && !b.isEmpty { flash.append((f, b)) }
        }
        if !flash.isEmpty {
            if opts.flashcardsToChoice && flash.count >= 2 {
                for (i, card) in flash.enumerated() {
                    let pool = flash.enumerated()
                        .filter { $0.offset != i && $0.element.1 != card.1 && $0.element.1.count <= 120 }
                        .map { $0.element.1 }
                    var answers: [String] = Array(Set(pool)).shuffled().prefix(3).map { $0 }
                    answers.append(card.1)
                    answers.shuffle()
                    qs.append(CQuestion(text: card.0, answers: answers,
                                        correct: [answers.firstIndex(of: card.1) ?? 0], timeLimit: opts.defaultTime))
                }
                warn.append("Wrong answers for \(flash.count) flashcards were picked at random from your other cards. Skim them before class.")
            } else {
                for card in flash { qs.append(CQuestion(text: card.0, answers: [card.1], correct: [0], timeLimit: opts.defaultTime)) }
                warn.append("Flashcards have one answer each; Kahoot and Blooket need at least 2.")
            }
        }
        if skippedCloze > 0 { warn.append("\(skippedCloze) cloze cards were skipped.") }
        if media { warn.append("Images and audio on cards aren't imported.") }
        guard !qs.isEmpty else { throw ConvError("No usable cards found in this deck.") }
        return (CQuiz(title: title, questions: qs), warn)
    }

    /// Recognises cards Shoquiz itself exported (options listed as "A. …" on the front).
    private static func parseChoice(_ front: String, _ back: String, time: Int) -> CQuestion? {
        let isOpt: (String) -> Bool = { $0.range(of: #"^[A-H]\. "#, options: .regularExpression) != nil }
        let fl = front.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        let optLines = fl.filter(isOpt)
        guard optLines.count >= 2 else { return nil }
        let text = fl.filter { !isOpt($0) && !$0.isEmpty }.joined(separator: "\n")
        let answers = optLines.map { String($0.dropFirst(3)) }
        var correct: [Int] = []
        var expl: [String] = []
        for l in back.components(separatedBy: "\n").map({ $0.trimmingCharacters(in: .whitespaces) }) where !l.isEmpty {
            if isOpt(l), let ch = l.unicodeScalars.first {
                let k = Int(ch.value) - 65
                if k >= 0 && k < answers.count { correct.append(k) }
            } else { expl.append(l) }
        }
        guard !correct.isEmpty else { return nil }
        return CQuestion(text: text, answers: answers, correct: correct, timeLimit: time, explanation: expl.joined(separator: " "))
    }
}

// MARK: - Playable website

enum WebsiteCodec {
    static func encode(_ quiz: CQuiz) throws -> Data {
        let html = template
            .replacingOccurrences(of: "__TITLE__", with: quiz.title.htmlEscaped)
            .replacingOccurrences(of: "__DATA__", with: try EnvelopeCodec.json(quiz))
        return Data(html.utf8)
    }

    static func decode(_ data: Data) throws -> (CQuiz, [String]) {
        let html = String(decoding: data, as: UTF8.self)
        guard let a = html.range(of: #"<script id="shoquiz-data" type="application/json">"#),
              let b = html.range(of: "</script>", range: a.upperBound..<html.endIndex)
        else { throw ConvError("This page wasn't made by the converter, so there's no quiz data to read.") }
        return try EnvelopeCodec.decode(Data(html[a.upperBound..<b.lowerBound].utf8))
    }

    private static let template = #"""
    <!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>__TITLE__</title>
    <style>
    :root{color-scheme:light dark;--bg:#f4f5f9;--card:#fff;--fg:#14161f;--mut:#6b7080;--acc:#5b5bf0;--ok:#1f9d55;--bad:#d64545}
    @media(prefers-color-scheme:dark){:root{--bg:#0f1117;--card:#1a1d27;--fg:#eef0f7;--mut:#9aa0b4}}
    body{margin:0;font:17px/1.4 -apple-system,system-ui,sans-serif;background:var(--bg);color:var(--fg);display:flex;justify-content:center;padding:24px}
    main{width:100%;max-width:640px}
    .card{background:var(--card);border-radius:20px;padding:24px;box-shadow:0 2px 12px #0002}
    h1{margin:0 0 8px;font-size:26px}.mut{color:var(--mut)}
    button{font:inherit;cursor:pointer;border:2px solid transparent;border-radius:14px;padding:14px 16px;background:var(--bg);color:var(--fg);text-align:left;width:100%;margin-top:10px}
    button.pri{background:var(--acc);color:#fff;text-align:center;font-weight:600}
    button.sel{border-color:var(--acc)}button.ok{border-color:var(--ok);background:#1f9d5522}button.bad{border-color:var(--bad);background:#d6454522}
    .bar{height:6px;border-radius:3px;background:var(--bg);overflow:hidden;margin:12px 0}.bar i{display:block;height:100%;background:var(--acc);transition:width .2s linear}
    </style></head><body><main><div class="card" id="app"></div></main>
    <script id="shoquiz-data" type="application/json">__DATA__</script>
    <script>
    const Q=JSON.parse(document.getElementById('shoquiz-data').textContent).quiz;
    const app=document.getElementById('app');let qs,i,score,missed,timer,opts={shuffle:true,timed:true};
    const shuf=a=>a.map(v=>[Math.random(),v]).sort((x,y)=>x[0]-y[0]).map(x=>x[1]);
    const esc=s=>String(s).replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
    function home(){app.innerHTML=`<h1>${esc(Q.title)}</h1><p class="mut">${Q.questions.length} questions</p>
    <label><input type="checkbox" id="sh" checked> Shuffle</label><br><label><input type="checkbox" id="tm" checked> Use timers</label>
    <button class="pri" onclick="start()">Start</button>`}
    function start(){opts.shuffle=document.getElementById('sh').checked;opts.timed=document.getElementById('tm').checked;
    qs=Q.questions.map(q=>{let o=q.answers.map((_,k)=>k);if(opts.shuffle)o=shuf(o);return{...q,o}});if(opts.shuffle)qs=shuf(qs);i=0;score=0;missed=[];show()}
    function show(){clearInterval(timer);const q=qs[i],multi=q.correct.length>1;let sel=new Set(),done=false;
    app.innerHTML=`<div class="mut">Question ${i+1} of ${qs.length}${multi?' · choose all that apply':''}</div><div class="bar"><i id="b" style="width:100%"></i></div><h2>${esc(q.text)}</h2><div id="o"></div><div id="f"></div>`;
    const box=document.getElementById('o');
    q.o.forEach(k=>{const b=document.createElement('button');b.textContent=q.answers[k];b.dataset.k=k;
    b.onclick=()=>{if(done)return;if(multi){sel.has(k)?sel.delete(k):sel.add(k);b.classList.toggle('sel')}else{sel=new Set([k]);finish()}};box.appendChild(b)});
    if(multi){const s=document.createElement('button');s.className='pri';s.textContent='Submit';s.onclick=()=>{if(!done)finish()};document.getElementById('f').appendChild(s)}
    function finish(){done=true;clearInterval(timer);const ok=q.correct.length===sel.size&&q.correct.every(c=>sel.has(c));
    box.querySelectorAll('button').forEach(b=>{const k=+b.dataset.k;b.classList.remove('sel');if(q.correct.includes(k))b.classList.add('ok');else if(sel.has(k))b.classList.add('bad')});
    if(ok)score++;else missed.push(q);
    document.getElementById('f').innerHTML=`<p>${ok?'✅ Correct!':'❌ Not quite.'} ${esc(q.explanation||'')}</p><button class="pri" onclick="next()">${i+1<qs.length?'Next':'See results'}</button>`}
    if(opts.timed&&q.timeLimit>0){const t0=Date.now(),ms=q.timeLimit*1000;timer=setInterval(()=>{const p=Math.max(0,1-(Date.now()-t0)/ms);document.getElementById('b').style.width=p*100+'%';if(p<=0)finish()},100)}}
    function next(){i++;i<qs.length?show():end()}
    function end(){app.innerHTML=`<h1>${score} / ${qs.length}</h1><p class="mut">${Math.round(100*score/qs.length)}%</p>${missed.length?'<h3>Review</h3>'+missed.map(q=>`<p><b>${esc(q.text)}</b><br>${q.correct.map(c=>esc(q.answers[c])).join(', ')}</p>`).join(''):'<p>Perfect score! 🎉</p>'}<button class="pri" onclick="home()">Play again</button>`}
    home();
    </script></body></html>
    """#
}
