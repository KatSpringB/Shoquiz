//
//  patch_group.swift
//  patch_group
//
//  Created by kat.
//
import Foundation

let path = "/Users/usergeneric/Documents/squiz/Shoquiz NiOS/Shoquiz NiOS/App/ContentView NiOS.swift"
var contents = try! String(contentsOfFile: path)

// 1. Find `var body: some View { \n \n \n Group {`
let searchHeader = """
    var body: some View {
        
        
        Group {
"""
let replaceHeader = """
    var body: some View {
        
        
        Group {
        Group {
"""

// 2. Find the match part
let searchMiddle = """
            ) {
                openInQuiz(match)
            }
        }
        
        .sheet(isPresented: $showStore) {
"""
let replaceMiddle = """
            ) {
                openInQuiz(match)
            }
        }
        }
        
        .sheet(isPresented: $showStore) {
"""

contents = contents.replacingOccurrences(of: searchHeader, with: replaceHeader)
contents = contents.replacingOccurrences(of: searchMiddle, with: replaceMiddle)

try! contents.write(toFile: path, atomically: true, encoding: .utf8)
print("Done inserting Group wrapper.")
