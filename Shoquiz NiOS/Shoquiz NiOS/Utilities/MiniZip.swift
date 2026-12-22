//
//  MiniZip.swift
//  MiniZip
//
//  Created by kat on 9/28/26.
//


import Foundation
import Compression

enum MiniZip {
    // MARK: Read (stored + deflate)
    static func read(_ data: Data) throws -> [String: Data] {
        let d = [UInt8](data)
        func u16(_ o: Int) -> Int { Int(d[o]) | Int(d[o + 1]) << 8 }
        func u32(_ o: Int) -> Int { u16(o) | u16(o + 2) << 16 }

        var e = d.count - 22
        while e >= 0 && !(d[e] == 0x50 && d[e + 1] == 0x4b && d[e + 2] == 5 && d[e + 3] == 6) { e -= 1 }
        guard e >= 0 else { throw ConvError("This isn't a valid zip-based file.") }

        let count = u16(e + 10)
        var p = u32(e + 16)
        var out: [String: Data] = [:]

        for _ in 0..<count {
            guard p + 46 <= d.count, u32(p) == 0x02014b50 else { throw ConvError("Corrupt zip directory.") }
            let method = u16(p + 10), cs = u32(p + 20), us = u32(p + 24)
            let nl = u16(p + 28), el = u16(p + 30), cl = u16(p + 32), lo = u32(p + 42)
            let name = String(decoding: d[(p + 46)..<(p + 46 + nl)], as: UTF8.self)
            p += 46 + nl + el + cl
            if name.hasSuffix("/") { continue }

            guard lo + 30 <= d.count else { throw ConvError("Corrupt zip entry.") }
            let start = lo + 30 + u16(lo + 26) + u16(lo + 28)
            guard start + cs <= d.count else { throw ConvError("Corrupt zip entry.") }
            let raw = Data(d[start..<(start + cs)])

            switch method {
            case 0: out[name] = raw
            case 8: out[name] = try inflate(raw, size: us)
            default: throw ConvError("Unsupported zip compression.")
            }
        }
        return out
    }

    private static func inflate(_ src: Data, size: Int) throws -> Data {
        if size == 0 { return Data() }
        var dst = [UInt8](repeating: 0, count: size)
        let n = src.withUnsafeBytes { raw -> Int in
            guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return 0 }
            return compression_decode_buffer(&dst, size, base, src.count, nil, COMPRESSION_ZLIB)
        }
        guard n == size else { throw ConvError("Couldn't decompress a file inside the archive.") }
        return Data(dst)
    }

    // MARK: Write (stored, no compression)
    private struct Bytes {
        var b: [UInt8] = []
        mutating func u16(_ v: Int) { b.append(UInt8(v & 255)); b.append(UInt8((v >> 8) & 255)) }
        mutating func u32(_ v: UInt32) { for i in 0..<4 { b.append(UInt8((v >> UInt32(8 * i)) & 255)) } }
    }

    static func write(_ files: [(String, Data)]) -> Data {
        var out = Data()
        var central = Bytes()
        for (name, data) in files {
            let nameB = Array(name.utf8)
            let crc = crc32(data)
            let size = UInt32(data.count)
            let offset = UInt32(out.count)

            var h = Bytes()
            h.u32(0x04034b50); h.u16(20); h.u16(0x0800); h.u16(0); h.u16(0); h.u16(0x21)
            h.u32(crc); h.u32(size); h.u32(size); h.u16(nameB.count); h.u16(0)
            out.append(contentsOf: h.b); out.append(contentsOf: nameB); out.append(data)

            central.u32(0x02014b50); central.u16(20); central.u16(20); central.u16(0x0800)
            central.u16(0); central.u16(0); central.u16(0x21)
            central.u32(crc); central.u32(size); central.u32(size)
            central.u16(nameB.count); central.u16(0); central.u16(0); central.u16(0); central.u16(0)
            central.u32(0); central.u32(offset)
            central.b.append(contentsOf: nameB)
        }
        let cStart = UInt32(out.count)
        out.append(contentsOf: central.b)
        var end = Bytes()
        end.u32(0x06054b50); end.u16(0); end.u16(0)
        end.u16(files.count); end.u16(files.count)
        end.u32(UInt32(central.b.count)); end.u32(cStart); end.u16(0)
        out.append(contentsOf: end.b)
        return out
    }

    private static let table: [UInt32] = (0..<256).map { i -> UInt32 in
        var c = UInt32(i)
        for _ in 0..<8 { c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1 }
        return c
    }
    private static func crc32(_ d: Data) -> UInt32 {
        var c: UInt32 = 0xFFFFFFFF
        for b in d { c = table[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8) }
        return ~c
    }
}
