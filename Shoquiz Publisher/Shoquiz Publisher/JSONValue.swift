//
//  JSONValue.swift
//  Git-Y
//
//  Created by kat on 11/29/26.
//


import Foundation

// MARK: - Order-preserving JSON

enum JSONValue {
    case string(String)
    case number(String)          // keeps the original text, so 1.0 stays 1.0
    case bool(Bool)
    case null
    case array([JSONValue])
    case object([JSONPair])

    func isArrayOfObjects(allowEmpty: Bool) -> Bool {
        guard case .array(let a) = self else { return false }
        if a.isEmpty { return allowEmpty }
        return a.allSatisfy { item in
            if case .object = item { return true }
            return false
        }
    }
}

struct JSONPair: Identifiable {
    let id = UUID()
    var key: String
    var value: JSONValue
}

struct JSONParseError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

// MARK: - Parser

struct JSONParser {
    private let s: [Unicode.Scalar]
    private var i = 0

    private init(_ text: String) { s = Array(text.unicodeScalars) }

    static func parse(_ text: String) throws -> JSONValue {
        var p = JSONParser(text)
        p.skipWS()
        let v = try p.value()
        p.skipWS()
        if p.i < p.s.count { throw p.fail("Unexpected content after the JSON value") }
        return v
    }

    private func fail(_ msg: String) -> JSONParseError {
        var line = 1, col = 1
        for k in 0..<min(i, s.count) {
            if s[k] == "\n" { line += 1; col = 1 } else { col += 1 }
        }
        return JSONParseError(message: "\(msg) (line \(line), column \(col))")
    }

    private mutating func skipWS() {
        while i < s.count, [" ", "\n", "\r", "\t", "\u{FEFF}"].contains(s[i]) { i += 1 }
    }

    private mutating func value() throws -> JSONValue {
        guard i < s.count else { throw fail("Unexpected end of file") }
        switch s[i] {
        case "{": return try object()
        case "[": return try array()
        case "\"": return .string(try string())
        case "t": try literal("true"); return .bool(true)
        case "f": try literal("false"); return .bool(false)
        case "n": try literal("null"); return .null
        default: return try number()
        }
    }

    private mutating func literal(_ word: String) throws {
        for u in word.unicodeScalars {
            guard i < s.count, s[i] == u else { throw fail("Invalid value") }
            i += 1
        }
    }

    private mutating func number() throws -> JSONValue {
        let start = i
        let allowed = "-+.eE0123456789".unicodeScalars
        while i < s.count, allowed.contains(s[i]) { i += 1 }
        guard i > start else { throw fail("Unexpected character") }
        let lexeme = String(String.UnicodeScalarView(s[start..<i]))
        guard Double(lexeme) != nil else { i = start; throw fail("Invalid number") }
        return .number(lexeme)
    }

    private mutating func hex4() throws -> UInt32 {
        guard i + 4 < s.count else { throw fail("Invalid unicode escape") }
        var v: UInt32 = 0
        for k in 1...4 {
            guard let d = Character(s[i + k]).hexDigitValue else { throw fail("Invalid unicode escape") }
            v = v * 16 + UInt32(d)
        }
        i += 4
        return v
    }

    private mutating func string() throws -> String {
        i += 1   // opening quote
        var out = String.UnicodeScalarView()
        while i < s.count {
            let c = s[i]
            if c == "\"" {
                i += 1
                return String(out)
            }
            if c == "\\" {
                i += 1
                guard i < s.count else { break }
                switch s[i] {
                case "\"": out.append("\"")
                case "\\": out.append("\\")
                case "/": out.append("/")
                case "b": out.append("\u{08}")
                case "f": out.append("\u{0C}")
                case "n": out.append("\n")
                case "r": out.append("\r")
                case "t": out.append("\t")
                case "u":
                    let hi = try hex4()
                    if (0xD800...0xDBFF).contains(hi), i + 6 < s.count, s[i + 1] == "\\", s[i + 2] == "u" {
                        i += 2
                        let lo = try hex4()
                        guard (0xDC00...0xDFFF).contains(lo),
                              let sc = Unicode.Scalar(0x10000 + ((hi - 0xD800) << 10) + (lo - 0xDC00))
                        else { throw fail("Invalid surrogate pair") }
                        out.append(sc)
                    } else if let sc = Unicode.Scalar(hi) {
                        out.append(sc)
                    } else {
                        out.append("\u{FFFD}")
                    }
                default:
                    throw fail("Invalid escape")
                }
                i += 1
            } else {
                out.append(c)
                i += 1
            }
        }
        throw fail("Unterminated string")
    }

    private mutating func array() throws -> JSONValue {
        i += 1
        var items: [JSONValue] = []
        skipWS()
        if i < s.count, s[i] == "]" { i += 1; return .array(items) }
        while true {
            skipWS()
            items.append(try value())
            skipWS()
            guard i < s.count else { throw fail("Unterminated array") }
            if s[i] == "," { i += 1; continue }
            if s[i] == "]" { i += 1; return .array(items) }
            throw fail("Expected , or ]")
        }
    }

    private mutating func object() throws -> JSONValue {
        i += 1
        var pairs: [JSONPair] = []
        skipWS()
        if i < s.count, s[i] == "}" { i += 1; return .object(pairs) }
        while true {
            skipWS()
            guard i < s.count, s[i] == "\"" else { throw fail("Expected a string key") }
            let key = try string()
            skipWS()
            guard i < s.count, s[i] == ":" else { throw fail("Expected :") }
            i += 1
            skipWS()
            let v = try value()
            pairs.append(JSONPair(key: key, value: v))
            skipWS()
            guard i < s.count else { throw fail("Unterminated object") }
            if s[i] == "," { i += 1; continue }
            if s[i] == "}" { i += 1; return .object(pairs) }
            throw fail("Expected , or }")
        }
    }
}

// MARK: - Writer

enum JSONWriter {
    /// `inlineAt`: the depth whose values are written on one line, like `{ "id": "x", "title": "y" }`.
    static func write(_ v: JSONValue, indent: String = "  ", level: Int = 0, inlineAt: Int? = nil) -> String {
        if let inlineAt, level == inlineAt { return inline(v) }

        switch v {
        case .string(let s): return quote(s)
        case .number(let n): return n
        case .bool(let b): return b ? "true" : "false"
        case .null: return "null"
        case .array(let a):
            if a.isEmpty { return "[]" }
            let pad = String(repeating: indent, count: level + 1)
            let items = a.map { pad + write($0, indent: indent, level: level + 1, inlineAt: inlineAt) }
            return "[\n" + items.joined(separator: ",\n") + "\n" + String(repeating: indent, count: level) + "]"
        case .object(let o):
            if o.isEmpty { return "{}" }
            let pad = String(repeating: indent, count: level + 1)
            let items = o.map {
                pad + quote($0.key) + ": " + write($0.value, indent: indent, level: level + 1, inlineAt: inlineAt)
            }
            return "{\n" + items.joined(separator: ",\n") + "\n" + String(repeating: indent, count: level) + "}"
        }
    }

    static func inline(_ v: JSONValue) -> String {
        switch v {
        case .array(let a):
            if a.isEmpty { return "[]" }
            return "[" + a.map { inline($0) }.joined(separator: ", ") + "]"
        case .object(let o):
            if o.isEmpty { return "{}" }
            return "{ " + o.map { quote($0.key) + ": " + inline($0.value) }.joined(separator: ", ") + " }"
        default:
            return write(v)
        }
    }

    static func quote(_ s: String) -> String {
        var out = "\""
        for u in s.unicodeScalars {
            switch u {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            case "\u{08}": out += "\\b"
            case "\u{0C}": out += "\\f"
            default:
                if u.value < 0x20 {
                    out += String(format: "\\u%04x", u.value)
                } else {
                    out.unicodeScalars.append(u)
                }
            }
        }
        return out + "\""
    }
}
