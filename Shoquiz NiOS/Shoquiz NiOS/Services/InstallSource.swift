//
//  InstallSource.swift
//  InstallSource
//
//  Created by kat on 10/24/26.
//


import SwiftUI

// MARK: - Install source detection

enum InstallSource {
    case appStore, testFlight, unknown   // unknown = Xcode / simulator / TrollStore / sideload

    static let current: InstallSource = {
        #if targetEnvironment(simulator)
        return .unknown
        #else
        guard let url = Bundle.main.appStoreReceiptURL,
              FileManager.default.fileExists(atPath: url.path) else {
            return .unknown
        }
        return url.lastPathComponent == "sandboxReceipt" ? .testFlight : .appStore
        #endif
    }()
}

// MARK: - Button style (glass on iOS 26+, bordered prominent before)

private struct ProminentLinkStyle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.buttonStyle(.glassProminent)
        } else {
            content.buttonStyle(.borderedProminent)
        }
    }
}

// MARK: - Buttons

struct SettingsLinkButtons: View {
    @Environment(\.openURL) private var openURL

    private let websiteURL    = URL(string: "https://shoquiz.vercel.app")!
    private let appStoreURL   = URL(string: "https://apps.apple.com/us/app/shoquiz/id6822096784")!
    private let testFlightURL = URL(string: "https://testflight.apple.com/join/wffB5fqq")!

    private let appStoreBlue = Color(red: 0.10, green: 0.55, blue: 1.0)


    private var showAppStore: Bool {
        !ShoquizBuildMode.isSideStore && InstallSource.current != .appStore
    }

    private var showTestFlight: Bool {
        !ShoquizBuildMode.isSideStore && InstallSource.current != .testFlight
    }

    var body: some View {
        VStack(spacing: 12) {
            Button {
                openURL(websiteURL)
            } label: {
                Label("Visit our website", systemImage: "globe")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .frame(maxHeight: 0.2)
            }
            .modifier(ProminentLinkStyle())
            .tint(.accentColor)

            if showAppStore {
                Button {
                    openURL(appStoreURL)
                } label: {
                    Label("Get on the App Store", systemImage: "apple.logo")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .frame(maxHeight: 0.2)
                }
                .modifier(ProminentLinkStyle())
                .tint(appStoreBlue)
            }

            if showTestFlight {
                Button {
                    openURL(testFlightURL)
                } label: {
                    Label("Join on TestFlight", systemImage: "airplane")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .frame(maxHeight: 0.2)
                }
                .modifier(ProminentLinkStyle())
                .tint(appStoreBlue)
            }
        }
        .controlSize(.large)
        .padding(.vertical, 8)
    }
}
