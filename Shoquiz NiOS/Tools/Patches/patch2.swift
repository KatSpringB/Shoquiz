//
//  patch2.swift
//  patch2
//
//  Created by kat.
//
import Foundation

let path = "/Users/usergeneric/Documents/squiz/Shoquiz NiOS/Shoquiz NiOS/App/ContentView NiOS.swift"
var contents = try! String(contentsOfFile: path)

// Patch rename folder alert
contents = contents.replacingOccurrences(of: """
        .alert(
            "Rename Folder",
            isPresented: Binding(
                get: { renameFolderTarget != nil },
                set: { if !$0 { renameFolderTarget = nil } }
            )
        )
""", with: """
        .alert(
            "Rename Folder",
            isPresented: Binding<Bool>(
                get: { self.renameFolderTarget != nil },
                set: { newValue in if !newValue { self.renameFolderTarget = nil } }
            )
        )
""")

// Patch shareFile sheet
contents = contents.replacingOccurrences(of: """
        .sheet(item: Binding(
            get: { shareFile.map { IdentifiableURL(url: $0) } },
            set: { shareFile = $0?.url }
        ))
""", with: """
        .sheet(item: Binding<IdentifiableURL?>(
            get: { self.shareFile.map { IdentifiableURL(url: $0) } },
            set: { self.shareFile = $0?.url }
        ))
""")

// Patch moveFileTarget sheet
contents = contents.replacingOccurrences(of: """
        .sheet(item: Binding(
            get: { moveFileTarget.map { IdentifiableURL(url: $0) } },
            set: { moveFileTarget = $0?.url }
        ))
""", with: """
        .sheet(item: Binding<IdentifiableURL?>(
            get: { self.moveFileTarget.map { IdentifiableURL(url: $0) } },
            set: { self.moveFileTarget = $0?.url }
        ))
""")

try! contents.write(toFile: path, atomically: true, encoding: .utf8)
print("Done patching.")
