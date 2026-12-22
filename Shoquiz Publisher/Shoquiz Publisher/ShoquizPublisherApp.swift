//
//  ShoquizPublisherApp.swift
//  Git-Y
//
//  Created by kat on 11/25/26.
//


import SwiftUI

@main
struct ShoquizPublisherApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .windowToolbarStyle(.unified(showsTitle: false))
        .defaultSize(width: 1120, height: 740)
        .commands {
            ToolbarCommands()
        }
    }
}
