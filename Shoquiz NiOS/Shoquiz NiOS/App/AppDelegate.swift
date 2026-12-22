//
//  AppDelegate.swift
//  AppDelegate
//
//  Created by kat on 9/4/26.
//


import UIKit
import Combine
import ClassKit
#if !targetEnvironment(macCatalyst)
import CarPlay
#endif

class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     continue userActivity: NSUserActivity,
                     restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void) -> Bool {
        if userActivity.isClassKitDeepLink, let path = userActivity.contextIdentifierPath {
            ClassKitManager.shared.openAssignment(path: path)
            return true
        }
        return false
    }

    func application(_ application: UIApplication,
                      didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        QuickActionManager.shared.updateDynamicShortcuts()
        return true
    }

    // Lets us attach a SceneDelegate so we can catch cold-launch quick actions
    func application(_ application: UIApplication,
                     configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
#if !targetEnvironment(macCatalyst)
        if !ShoquizBuildMode.isSideStore,
           #available(iOS 26.4, *),
           connectingSceneSession.role == .carTemplateApplication {
            let configuration = UISceneConfiguration(
                name: "CarPlay",
                sessionRole: connectingSceneSession.role
            )
            configuration.sceneClass = CPTemplateApplicationScene.self
            configuration.delegateClass = CarPlaySceneDelegate.self
            return configuration
        }
#endif
        let config = UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
        config.delegateClass = SceneDelegate.self
        return config
    }

    // Handles quick action taps while app is running in background/foreground
    func application(_ application: UIApplication,
                      performActionFor shortcutItem: UIApplicationShortcutItem,
                      completionHandler: @escaping (Bool) -> Void) {
        QuickActionManager.shared.handle(shortcutItem: shortcutItem)
        completionHandler(true)
    }
}
