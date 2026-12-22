//
//  patch_enum.swift
//  patch_enum
//
//  Created by kat.
//
import Foundation

let path = "/Users/usergeneric/Documents/squiz/Shoquiz NiOS/Shoquiz NiOS/App/ContentView NiOS.swift"
var contents = try! String(contentsOfFile: path)

let enumCode = """
enum LibraryMode: String, CaseIterable, Identifiable {
    case normal
    case simple
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .normal: return "Standard"
        case .simple: return "Simple"
        }
    }
    var subtitle: String {
        switch self {
        case .normal: return "Standard experience"
        case .simple: return "Simple experience"
        }
    }
}

"""

if let range = contents.range(of: "import SwiftUI") {
    contents.insert(contentsOf: enumCode, at: range.upperBound)
    try! contents.write(toFile: path, atomically: true, encoding: .utf8)
} else {
    contents = enumCode + contents
    try! contents.write(toFile: path, atomically: true, encoding: .utf8)
}
print("Done adding enum")
