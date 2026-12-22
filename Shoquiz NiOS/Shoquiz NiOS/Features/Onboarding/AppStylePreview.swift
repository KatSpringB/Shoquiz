//
//  AppStylePreview.swift
//  AppStylePreview
//
//  Created by kat on 10/8/26.
//


import SwiftUI
import UIKit

// MARK: - Dummy (non-functional) preview of an app style, built on real UIKit bars

struct AppStylePreview: View {
    let mode: LibraryMode

    @Environment(\.colorScheme) private var scheme
    @AppStorage("trophieson") private var trophieson: Bool = false

    // Opposite of whatever the system is currently in
    private var flipped: UIUserInterfaceStyle { scheme == .dark ? .light : .dark }

    var body: some View {
        PreviewTabController(mode: mode, trophies: trophieson, style: flipped)
            .id("\(mode.rawValue)-\(trophieson)")   // rebuild when mode/trophies change
            .frame(height: 300)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Color.secondary.opacity(0.3), lineWidth: 1)
            )
            .allowsHitTesting(false)                 // dummy, nothing is tappable
            .accessibilityHidden(true)
    }
}

// MARK: - Real UITabBarController with empty pages

private struct PreviewTabController: UIViewControllerRepresentable {
    let mode: LibraryMode
    let trophies: Bool
    let style: UIUserInterfaceStyle

    private struct Item {
        let title: String
        let symbol: String
    }

    private var hasSearchTab: Bool {
        mode != .simple && mode != .teacher && mode != .normal
    }

    private var items: [Item] {
        switch mode {
        case .simple:
            return [
                Item(title: "Tests", symbol: "questionmark.text.page.fill"),
                Item(title: "Stars", symbol: "star.fill")
            ]
        default:
            var t = [Item(title: "Library", symbol: "folder.fill")]
            if trophies { t.append(Item(title: "Trophies", symbol: "trophy")) }
            t.append(Item(title: "Planner", symbol: "calendar"))
            if mode == .teacher {
                t.append(Item(title: "Converter", symbol: "doc.on.doc.fill"))
                t.append(Item(title: "Web Builder", symbol: "globe"))
            }
            if mode == .normal {
                t.append(Item(title: "Analytics", symbol: "chart.xyaxis.line"))
            }
            t.append(Item(title: "Maker", symbol: "hammer.fill"))
            return t
        }
    }

    func makeUIViewController(context: Context) -> UITabBarController {
        let tbc = UITabBarController()
        tbc.overrideUserInterfaceStyle = style

        let large = (mode == .simple)

        if #available(iOS 26.0, *), hasSearchTab {
            // iOS 26+: UISearchTab renders as the search circle
            var tabs: [UITab] = items.map { item in
                UITab(
                    title: item.title,
                    image: UIImage(systemName: item.symbol),
                    identifier: item.title
                ) { _ in
                    makeNav(title: item.title, large: large)
                }
            }
            tabs.append(UISearchTab { _ in
                makeNav(title: "Search", large: large)
            })
            tbc.tabs = tabs
        } else {
            // Below iOS 26 (or modes without search): plain tabs, no search button
            let navs: [UIViewController] = items.map { item in
                let nav = makeNav(title: item.title, large: large)
                nav.tabBarItem = UITabBarItem(
                    title: item.title,
                    image: UIImage(systemName: item.symbol),
                    selectedImage: nil
                )
                return nav
            }
            tbc.setViewControllers(navs, animated: false)
        }

        return tbc
    }

    func updateUIViewController(_ tbc: UITabBarController, context: Context) {
        tbc.overrideUserInterfaceStyle = style
    }

    // Empty page with a real nav bar and a dummy toolbar
    private func makeNav(title: String, large: Bool) -> UINavigationController {
        let vc = UIViewController()
        vc.title = title
        vc.view.backgroundColor = .systemBackground
        vc.navigationItem.leftBarButtonItem = UIBarButtonItem(
            image: UIImage(systemName: "gearshape"),
            style: .plain, target: nil, action: nil
        )
        vc.navigationItem.rightBarButtonItem = UIBarButtonItem(
            image: UIImage(systemName: "plus"),
            style: .plain, target: nil, action: nil
        )
        vc.navigationItem.largeTitleDisplayMode = large ? .always : .never

        let nav = UINavigationController(rootViewController: vc)
        nav.navigationBar.prefersLargeTitles = large
        return nav
    }
}
