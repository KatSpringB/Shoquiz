//
//  TabView.swift
//  Shoquiz 2
//

import Foundation
import SwiftUI
import Security

protocol ShoquizDirectContainerMigrationProvider {
    func copyAppData(for bundleIdentifier: String, into destination: URL) async throws
}

enum ShoquizDirectContainerMigration {
    static let provider: (any ShoquizDirectContainerMigrationProvider)? = ShoquizContainerMigrationProvider()

    static func migrate(bundleIdentifier: String, into destination: URL) async throws {
        guard let provider else {
            throw NSError(
                domain: "ShoquizDataMigration",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Direct app-container import is not available in this build."]
            )
        }
        try await provider.copyAppData(for: bundleIdentifier, into: destination)
    }
}

private struct ShoquizContainerMigrationProvider: ShoquizDirectContainerMigrationProvider {
    func copyAppData(for bundleIdentifier: String, into destination: URL) async throws {
        try await ShoquizContainerImporter.copyAppData(for: bundleIdentifier, into: destination)
    }
}

private enum ShoquizCatalogApp: String, CaseIterable, Identifiable {
    case shoquiz = "ido.Shoquiz-NiOS"
    case blusher = "idol.ios.IPSW-------------"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .shoquiz: "Shoquiz"
        case .blusher: "Blusher"
        }
    }
}

@MainActor
private final class ShoquizCatalogModel: ObservableObject {
    static let sourceURL = URL(string: "https://shoquiz.vercel.app/api/sidestore-source")!

    @Published private(set) var source: AltStoreSource?
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let (loadedSource, _) = try await AltStoreSourceLoader.load(from: Self.sourceURL)
            source = loadedSource
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func app(for catalogApp: ShoquizCatalogApp) -> AltStoreSourceApp? {
        source?.apps.first { $0.bundleIdentifier == catalogApp.rawValue }
    }
}

private struct ShoquizHomeView: View {
    @EnvironmentObject private var sharedModel: SharedModel
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var catalog = ShoquizCatalogModel()
    @State private var errorMessage: String?
    @State private var installingBundleID: String?
    @State private var installTargetVersion: String?
    @State private var installTargetBuildVersion: String?

    private var installedVersionSignature: String {
        (sharedModel.apps + sharedModel.hiddenApps)
            .map { "\($0.bundleIdentifier):\($0.version)" }
            .sorted()
            .joined(separator: "|")
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Shoquiz 2")
                            .font(.largeTitle.bold())
                        Text("Your Shoquiz apps, ready to open.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 12)

                    NavigationLink {
                        ShoquizSettingsView()
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "gearshape.fill")
                                .font(.title2)
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 48, height: 48)
                                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Shoquiz 2 Settings")
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text("Signing, JIT, and help")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(16)
                        .background(.background, in: RoundedRectangle(cornerRadius: 20))
                        .overlay(RoundedRectangle(cornerRadius: 20).stroke(.quaternary, lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Your apps")
                                .font(.title2.bold())
                            Spacer()
                            if catalog.isLoading {
                                ProgressView()
                            } else {
                                Button {
                                    Task { await catalog.refresh() }
                                } label: {
                                    Image(systemName: "arrow.clockwise")
                                }
                                .accessibilityLabel("Refresh app versions")
                            }
                        }

                        ForEach(ShoquizCatalogApp.allCases) { catalogApp in
                            appCard(catalogApp)
                        }

                        if let error = catalog.errorMessage {
                            Text("Could not load the Shoquiz app catalog: \(error)")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 4)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .refreshable { await catalog.refresh() }
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .task { await catalog.refresh() }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                Task { await catalog.refresh() }
            }
        }
        .onChange(of: installedVersionSignature) { _ in
            guard let installingBundleID else { return }
            let installed = installedApp(bundleID: installingBundleID)
            if let installed,
               !appNeedsUpdate(installed: installed, latestVersion: installTargetVersion, latestBuildVersion: installTargetBuildVersion) {
                self.installingBundleID = nil
                installTargetVersion = nil
                installTargetBuildVersion = nil
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.ShoquizInstallFailedNotification)) { notification in
            errorMessage = notification.object as? String ?? "The app could not be installed."
            installingBundleID = nil
            installTargetVersion = nil
            installTargetBuildVersion = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: NSNotification.ShoquizInstallFinishedNotification)) { _ in
            installingBundleID = nil
            installTargetVersion = nil
            installTargetBuildVersion = nil
        }
        .alert("Shoquiz 2", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    @ViewBuilder
    private func appCard(_ catalogApp: ShoquizCatalogApp) -> some View {
        let sourceApp = catalog.app(for: catalogApp)
        let installed = installedApp(bundleID: catalogApp.rawValue)
        let latest = sourceApp?.latestVersion
        let latestVersion = latest?.version
        let needsUpdate = installed.map {
            appNeedsUpdate(installed: $0, latestVersion: latestVersion, latestBuildVersion: latest?.buildVersion)
        } ?? false
        let title: String = {
            if installingBundleID == catalogApp.rawValue { return "Installing \(catalogApp.displayName)…" }
            guard installed != nil else { return "Install \(catalogApp.displayName)" }
            return needsUpdate ? "Update \(catalogApp.displayName)" : "Open \(catalogApp.displayName)"
        }()

        HStack(spacing: 14) {
            appIcon(sourceApp?.iconURL)
            VStack(alignment: .leading, spacing: 5) {
                Text(catalogApp.displayName)
                    .font(.headline)
                Text(sourceApp?.subtitle ?? (catalogApp == .shoquiz ? "Study with Shoquiz" : "Track iOS updates"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                if let latestVersion {
                    Text("Version \(latestVersion)")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                Button {
                    Task { await performAction(for: catalogApp) }
                } label: {
                    HStack(spacing: 7) {
                        if installingBundleID == catalogApp.rawValue {
                            ProgressView().tint(.white)
                        }
                        Text(title)
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .foregroundStyle(.white)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .disabled(catalog.isLoading || sourceApp?.latestVersion == nil || installingBundleID != nil)
                .padding(.top, 5)
            }
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(.quaternary, lineWidth: 1))
    }

    @ViewBuilder
    private func appIcon(_ url: URL?) -> some View {
        if let url {
            AsyncImage(url: url) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Image(systemName: "app.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.secondary)
                    .padding(10)
                    .background(Color(uiColor: .tertiarySystemGroupedBackground))
            }
            .frame(width: 58, height: 58)
            .clipShape(RoundedRectangle(cornerRadius: 14))
        } else {
            Image(systemName: "app.fill")
                .font(.title)
                .foregroundStyle(.secondary)
                .frame(width: 58, height: 58)
                .background(Color(uiColor: .tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
        }
    }

    private func installedApp(bundleID: String) -> LCAppModel? {
        (sharedModel.apps + sharedModel.hiddenApps).first { $0.bundleIdentifier == bundleID }
    }

    private func appNeedsUpdate(installed: LCAppModel, latestVersion: String?, latestBuildVersion: String?) -> Bool {
        guard let latestVersion else { return false }
        let versionComparison = installed.version.compare(latestVersion, options: .numeric)
        if versionComparison != .orderedSame {
            return versionComparison == .orderedAscending
        }
        guard let latestBuildVersion else { return false }
        return installed.buildVersion.compare(latestBuildVersion, options: .numeric) == .orderedAscending
    }

    @MainActor
    private func performAction(for catalogApp: ShoquizCatalogApp) async {
        if catalog.app(for: catalogApp)?.latestVersion == nil {
            await catalog.refresh()
        }
        guard let sourceApp = catalog.app(for: catalogApp),
              let latest = sourceApp.latestVersion else {
            errorMessage = "\(catalogApp.displayName) is not available in the Shoquiz source right now."
            return
        }

        if let installed = installedApp(bundleID: catalogApp.rawValue),
           !appNeedsUpdate(installed: installed, latestVersion: latest.version, latestBuildVersion: latest.buildVersion) {
            if installed.appInfo.isLocked && !sharedModel.isHiddenAppUnlocked {
                do {
                    guard try await LCUtils.authenticateUser() else { return }
                } catch {
                    errorMessage = error.localizedDescription
                    return
                }
            }
            do {
                try await installed.runApp()
            } catch {
                errorMessage = error.localizedDescription
            }
            return
        }

        installingBundleID = catalogApp.rawValue
        installTargetVersion = latest.version
        installTargetBuildVersion = latest.buildVersion
        NotificationCenter.default.post(
            name: NSNotification.InstallAppNotification,
            object: ["url": latest.downloadURL, "shoquizBundleIdentifier": catalogApp.rawValue]
        )
    }
}

private struct ShoquizSettingsView: View {
    @AppStorage("LCJITEnablerType", store: LCUtils.appGroupUserDefault) private var jitEnabler: JITEnablerType = .SideJITServer
    @AppStorage("LCSideJITServerAddress", store: LCUtils.appGroupUserDefault) private var sideJITServerAddress = ""
    @AppStorage("LCDeviceUDID", store: LCUtils.appGroupUserDefault) private var deviceUDID = ""
    @State private var certificateStatus = ""

    var body: some View {
        Form {
            Section("Signing") {
                HStack {
                    Text("Certificate")
                    Spacer()
                    Text(certificateStatus)
                        .foregroundStyle(.secondary)
                }
                Button("Import or refresh from SideStore") {
                    openCertificateImport()
                }
            }

            Section {
                Picker("JIT method", selection: $jitEnabler) {
                    ForEach(JITEnablerType.allCases) { type in
                        Text(type.displayName).tag(type)
                    }
                }
                if jitEnabler == .SideJITServer || jitEnabler == .JITStreamerEBLegacy {
                    TextField("JIT server address", text: $sideJITServerAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                if jitEnabler == .SideJITServer {
                    TextField("Device UDID", text: $deviceUDID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            } header: {
                Text("JIT")
            } footer: {
                Text("Only configure JIT if an app asks for it.")
            }

            Section("Help") {
                NavigationLink("Check JIT setup") {
                    LCJITLessDiagnoseView()
                }
            }

            Section("Data migration") {
                NavigationLink("Import from an installed App Store app") {
                    ShoquizDirectContainerMigrationView()
                }
            }
        }
        .navigationTitle("Shoquiz 2 Settings")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: updateCertificateStatus)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            updateCertificateStatus()
        }
    }

    private func updateCertificateStatus() {
        let hasCertificate = LCSharedUtils.certificatePassword() != nil
        certificateStatus = hasCertificate ? "Ready" : "Not set up"
    }

    private func openCertificateImport() {
        let storeScheme = LCUtils.store() == .AltStore ? "altstore-classic" : "sidestore"
        let callback = "livecontainer://certificate?cert=$(BASE64_CERT)&password=$(PASSWORD)"
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        let encodedCallback = callback.addingPercentEncoding(withAllowedCharacters: allowed) ?? callback
        guard let url = URL(string: "\(storeScheme)://certificate?callback_template=\(encodedCallback)") else { return }
        UIApplication.shared.open(url)
    }
}

private struct ShoquizDirectContainerMigrationView: View {
    @EnvironmentObject private var sharedModel: SharedModel
    @State private var isImporting = false
    @State private var errorMessage: String?
    @State private var successMessage: String?

    var body: some View {
        Form {
            Section {
                if shoquizApp == nil {
                    Text("Install Shoquiz in Shoquiz 2 before importing its data.")
                        .foregroundStyle(.secondary)
                } else {
                    Text("Copy the data from the installed Shoquiz app into a new Shoquiz 2 container. Your original Shoquiz data is left untouched.")
                        .foregroundStyle(.secondary)
                    Button {
                        Task { await importShoquizData() }
                    } label: {
                        HStack {
                            Text(isImporting ? "Importing Shoquiz data…" : "Import Shoquiz data")
                            Spacer()
                            if isImporting {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(isImporting)
                }
            } header: {
                Text("Shoquiz")
            } footer: {
                Text("The imported container becomes Shoquiz 2's selected container.")
            }
        }
        .navigationTitle("Data migration")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Import failed", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
        .alert("Import complete", isPresented: Binding(
            get: { successMessage != nil },
            set: { if !$0 { successMessage = nil } }
        )) {
            Button("OK", role: .cancel) { successMessage = nil }
        } message: {
            Text(successMessage ?? "")
        }
    }

    private var shoquizApp: LCAppModel? {
        (sharedModel.apps + sharedModel.hiddenApps).first {
            $0.bundleIdentifier == ShoquizContainerImporter.shoquizBundleIdentifier
        }
    }

    @MainActor
    private func importShoquizData() async {
        guard let app = shoquizApp else { return }
        isImporting = true
        defer { isImporting = false }

        let folderName = UUID().uuidString
        let destinationRoot = app.uiIsShared ? LCPath.lcGroupDataPath : LCPath.dataPath
        let destination = destinationRoot.appendingPathComponent(folderName, isDirectory: true)
        let fileManager = FileManager.default
        var committed = false

        do {
            if app.uiIsShared {
                try LCPath.ensureAppGroupPaths()
            } else {
                try fileManager.createDirectory(at: LCPath.dataPath, withIntermediateDirectories: true)
            }
            try fileManager.createDirectory(at: destination, withIntermediateDirectories: false)

            try await ShoquizDirectContainerMigration.migrate(
                bundleIdentifier: ShoquizContainerImporter.shoquizBundleIdentifier,
                into: destination
            )

            let container = LCContainer(
                folderName: folderName,
                name: "Imported Shoquiz",
                isShared: app.uiIsShared
            )
            let usedKeychainGroups = Set(app.uiContainers.map(\.keychainGroupId).filter { $0 >= 0 })
            guard let keychainGroup = (0..<SharedModel.keychainAccessGroupCount).first(where: { !usedKeychainGroups.contains($0) }) else {
                throw "Shoquiz 2 has no free keychain container slots."
            }
            container.makeLCContainerInfoPlist(
                appIdentifier: ShoquizContainerImporter.shoquizBundleIdentifier,
                keychainGroupId: keychainGroup
            )

            app.uiContainers.append(container)
            app.uiSelectedContainer = container
            app.appInfo.containers = app.uiContainers
            app.appInfo.dataUUID = folderName
            app.uiDefaultDataFolder = folderName
            if !app.uiIsShared {
                sharedModel.appDataFolderNames.append(folderName)
            }

            committed = true
            successMessage = "Shoquiz data was imported into a new Shoquiz 2 container."
        } catch {
            errorMessage = error.localizedDescription
        }

        if !committed {
            try? fileManager.removeItem(at: destination)
        }
    }
}

struct LCTabView: View {
    @State private var errorShow = false
    @State private var crashReportShow = false
    @State private var errorInfo = ""

    @EnvironmentObject private var sharedModel: SharedModel
    @EnvironmentObject private var sceneDelegate: SceneDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var shouldToggleMainWindowOpen = false
    @StateObject private var downloadHelper = DownloadHelper()

    private let disconnectPublisher = NotificationCenter.default.publisher(for: UIScene.didDisconnectNotification)

    var body: some View {
        ZStack {
            ShoquizHomeView()
                .environmentObject(downloadHelper)
                .zIndex(1)

            // The existing installer owns signing, replacement, and launch setup. Keep it
            // mounted for those operations while keeping its general-purpose UI out of Shoquiz.
            LCAppListView()
                .environmentObject(downloadHelper)
                .frame(width: 1, height: 1)
                .opacity(0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .downloadAlert(helper: downloadHelper)
        .environmentObject(downloadHelper)
        .alert("Error", isPresented: $errorShow) {
            Button("OK", role: .cancel) { }
            Button("Copy") { UIPasteboard.general.string = errorInfo }
        } message: {
            Text(errorInfo)
        }
        .sheet(isPresented: $crashReportShow) {
            NavigationView {
                ScrollView {
                    Text(errorInfo)
                        .font(.system(size: 12).monospaced())
                        .textSelection(.enabled)
                        .padding(.horizontal)
                }
                .navigationTitle("Error")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        if #available(iOS 16.0, *),
                           let log = UserDefaults.lcShared().url(forKey: "LC32BitTranslationLayerLogFile") {
                            ShareLink(item: log)
                        } else {
                            Button("Copy") { UIPasteboard.general.string = errorInfo }
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { crashReportShow = false }
                    }
                }
            }
        }
        .task {
            closeDuplicatedWindow()
            checkLastLaunchError()
            checkTeamId()
            checkAndSaveBundleId()
            checkGetTaskAllow()
        }
        .onReceive(disconnectPublisher) { notification in
            if let ownScene = sceneDelegate.window?.windowScene,
               let disconnectedScene = notification.object as? UIWindowScene,
               ownScene == disconnectedScene, shouldToggleMainWindowOpen {
                DataManager.shared.model.mainWindowOpened = false
            }
        }
        .onOpenURL(perform: handleOpenURL)
        .onChange(of: scenePhase) { phase in
            if phase == .background && sceneDelegate.window?.windowScene == nil {
                DataManager.shared.model.mainWindowOpened = false
            }
        }
    }

    private func handleOpenURL(_ url: URL) {
        guard url.host?.lowercased() == "certificate",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        let query = components.queryItems?.reduce(into: [String: String]()) {
            $0[$1.name.lowercased()] = $1.value
        } ?? [:]
        guard let encodedCertificate = query["cert"]?.removingPercentEncoding,
              let password = query["password"],
              let certificate = Data(base64Encoded: encodedCertificate) else { return }
        LCUtils.appGroupUserDefault.set(certificate, forKey: "LCCertificateData")
        LCUtils.appGroupUserDefault.set(password, forKey: "LCCertificatePassword")
        LCUtils.appGroupUserDefault.set(Date.now, forKey: "LCCertificateUpdateDate")
        UserDefaults.standard.set(LCSharedUtils.appGroupID(), forKey: "LCAppGroupID")
    }

    private func closeDuplicatedWindow() {
        if let session = sceneDelegate.window?.windowScene?.session,
           DataManager.shared.model.mainWindowOpened {
            UIApplication.shared.requestSceneSessionDestruction(session, options: nil) { error in
                print(error)
            }
        } else {
            shouldToggleMainWindowOpen = true
        }
        DataManager.shared.model.mainWindowOpened = true
    }

    private func checkLastLaunchError() {
        var message = UserDefaults.standard.string(forKey: "error")
        if message == nil && UserDefaults.standard.bool(forKey: "SigningInProgress") {
            message = "The previous signing operation did not finish."
            UserDefaults.standard.removeObject(forKey: "SigningInProgress")
        }
        guard let message else { return }
        UserDefaults.standard.removeObject(forKey: "error")
        errorInfo = message
        crashReportShow = true
    }

    private func checkTeamId() {
        if let certificateTeamID = UserDefaults.standard.string(forKey: "LCCertificateTeamId") {
            guard DataManager.shared.model.multiLCStatus == 2 else { return }
            guard let primaryTeamID = Bundle.main.infoDictionary?["PrimaryLiveContainerTeamId"] as? String else {
                print("Unable to find PrimaryLiveContainerTeamId")
                return
            }
            if certificateTeamID != primaryTeamID {
                errorInfo = "lc.settings.multiLC.teamIdMismatch".loc
                errorShow = true
            }
            return
        }

        guard let currentTeamID = LCSharedUtils.teamIdentifier() else {
            print("Failed to determine team id.")
            return
        }
        if DataManager.shared.model.multiLCStatus == 2 {
            guard let primaryTeamID = Bundle.main.infoDictionary?["PrimaryLiveContainerTeamId"] as? String else {
                print("Unable to find PrimaryLiveContainerTeamId")
                return
            }
            if currentTeamID != primaryTeamID {
                errorInfo = "lc.settings.multiLC.teamIdMismatch".loc
                errorShow = true
                return
            }
        }
        UserDefaults.standard.set(currentTeamID, forKey: "LCCertificateTeamId")
    }

    private func checkAndSaveBundleId() {
        if DataManager.shared.model.multiLCStatus == 2 {
            let scheme = UserDefaults.lcAppUrlScheme() ?? ""
            LCUtils.appGroupUserDefault.set(Bundle.main.bundleIdentifier, forKey: "LCBundleID.\(scheme)")
        }
        guard !UserDefaults.standard.bool(forKey: "LCBundleIdChecked") else { return }
        let task = SecTaskCreateFromSelf(nil)
        guard let value = SecTaskCopyValueForEntitlement(task, "application-identifier" as CFString, nil),
              let appIdentifier = value.takeRetainedValue() as? String,
              let bundleID = Bundle.main.bundleIdentifier else { return }
        let installedBundleID = appIdentifier.count > 11 ? String(appIdentifier.dropFirst(11)) : appIdentifier
        if bundleID != installedBundleID {
            errorInfo = "The installed app identifier does not match its signing identifier."
            errorShow = true
        }
        UserDefaults.standard.set(true, forKey: "LCBundleIdChecked")
    }

    private func checkGetTaskAllow() {
        let task = SecTaskCreateFromSelf(nil)
        guard let value = SecTaskCopyValueForEntitlement(task, "get-task-allow" as CFString, nil),
              (value.takeRetainedValue() as? NSNumber)?.boolValue == true else {
            errorInfo = "Shoquiz 2 needs a development-signed build to launch apps."
            errorShow = true
            return
        }
    }
}
