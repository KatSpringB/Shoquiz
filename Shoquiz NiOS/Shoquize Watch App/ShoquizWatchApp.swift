//
//  ShoquizWatchApp.swift
//  ShoquizWatchApp
//
//  Created by kat on 11/22/26.
//


import SwiftUI

@main
struct ShoquizWatchApp: App {
    @StateObject private var store = WatchStore.shared

    var body: some Scene {
        WindowGroup {
            QuizListView()
                .environmentObject(store)
        }
    }
}