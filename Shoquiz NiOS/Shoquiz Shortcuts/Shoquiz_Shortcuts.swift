//
//  Shoquiz_Shortcuts.swift
//  Shoquiz_Shortcuts
//
//  Created by User Generic on 8/20/26.
//

import AppIntents

struct Shoquiz_Shortcuts: AppIntent {
    static var title: LocalizedStringResource { "Shoquiz Shortcuts" }
    
    func perform() async throws -> some IntentResult {
        return .result()
    }
}
