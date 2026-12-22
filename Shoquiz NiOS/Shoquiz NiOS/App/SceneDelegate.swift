//
//  SceneDelegate.swift
//  SceneDelegate
//
//  Created by kat on 9/4/26.
//


import UIKit

class SceneDelegate: NSObject, UIWindowSceneDelegate {

    // Catches a quick action that cold-launched the app
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        if let shortcutItem = connectionOptions.shortcutItem {
            QuickActionManager.shared.pendingShortcutItem = shortcutItem
        }
    }

    func windowScene(_ windowScene: UIWindowScene,
                      performActionFor shortcutItem: UIApplicationShortcutItem,
                      completionHandler: @escaping (Bool) -> Void) {
        QuickActionManager.shared.handle(shortcutItem: shortcutItem)
        completionHandler(true)
    }
}
