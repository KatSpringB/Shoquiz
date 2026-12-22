//
//  patch.swift
//  patch
//
//  Created by kat.
//
import Foundation

let path = "/Users/usergeneric/Documents/squiz/Shoquiz NiOS/Shoquiz NiOS/App/ContentView NiOS.swift"
var contents = try! String(contentsOfFile: path)

let target = """
        .confirmationDialog(   
            menuFile != nil ? displayName(for: menuFile!) : "",
            isPresented: Binding(
                get: { menuFile != nil },
                set: { if !$0 { menuFile = nil } }
            ),
            presenting: menuFile
        ) { file in
"""

let replacement = """
        .confirmationDialog(   
            Text(menuFile != nil ? displayName(for: menuFile!) : ""),
            isPresented: Binding<Bool>(
                get: { self.menuFile != nil },
                set: { newValue in if !newValue { self.menuFile = nil } }
            ),
            presenting: menuFile
        ) { (file: URL) in
"""

contents = contents.replacingOccurrences(of: target, with: replacement)
try! contents.write(toFile: path, atomically: true, encoding: .utf8)

