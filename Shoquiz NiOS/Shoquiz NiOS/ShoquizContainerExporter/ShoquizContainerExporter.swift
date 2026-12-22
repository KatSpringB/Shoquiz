import Foundation
import SwiftUI
import Darwin

enum ShoquizContainerTransferError: LocalizedError {
    case unavailableForBuild
    case unsupportedSystem
    case unableToEnumerateContainers
    case noExistingContainer
    case unableToAccessContainer
    case copyFailed(String)

    var errorDescription: String? {
        switch self {
        case .unavailableForBuild:
            return "Container transfer is only available in SideStore builds."
        case .unsupportedSystem:
            return "Container transfer is not supported on this iOS version."
        case .unableToEnumerateContainers:
            return "Shoquiz couldn't inspect the installed app containers."
        case .noExistingContainer:
            return "No previous Shoquiz app container was found on this device."
        case .unableToAccessContainer:
            return "Shoquiz found the previous container but couldn't access it."
        case .copyFailed(let message):
            return "Shoquiz couldn't finish transferring the container: \(message)"
        }
    }
}

struct ShoquizContainerTransferResult: Sendable {
    nonisolated init() { }
}

enum ShoquizContainerExporter {
    nonisolated private static let targetBundleIdentifier = "ido.Shoquiz-NiOS"
    nonisolated private static let appGroupIdentifier = "group.ido.Shoquiz-NiOS"
    nonisolated private static let dataContainersPath = "/private/var/mobile/Containers/Data/Application"

    static var isAvailable: Bool {
#if targetEnvironment(macCatalyst)
        false
#else
        // hotd0g is the fallback route for iOS 15+, while worse_query remains
        // the faster route on systems where it is available.
        return ShoquizBuildMode.isSideStore
#endif
    }

    /// Copies the data container belonging to an older installed Shoquiz app
    /// into this SideStore install. The expensive inode scan runs off the main
    /// actor so the settings and onboarding screens stay responsive.
    static func transferExistingContainer() async throws -> ShoquizContainerTransferResult {
#if targetEnvironment(macCatalyst)
        throw ShoquizContainerTransferError.unsupportedSystem
#else
        guard ShoquizBuildMode.isSideStore else {
            throw ShoquizContainerTransferError.unavailableForBuild
        }

        return try await Task.detached(priority: .userInitiated) {
            try Self.performTransfer()
        }.value
#endif
    }

#if !targetEnvironment(macCatalyst)
    private struct GrantedContainer {
        let path: String
        let worseQueryHandle: Int64?
    }

    private nonisolated static func performTransfer() throws -> ShoquizContainerTransferResult {
        guard #available(iOS 15.0, *) else {
            throw ShoquizContainerTransferError.unsupportedSystem
        }

        let source = try findPreviousContainer()
        defer {
            if let handle = source.worseQueryHandle {
                worse_query_release(handle)
            }
        }

        do {
            try copyContainerContents(
                from: URL(fileURLWithPath: source.path, isDirectory: true),
                to: currentContainerURL()
            )
        } catch {
            throw ShoquizContainerTransferError.copyFailed(error.localizedDescription)
        }

        return ShoquizContainerTransferResult()
    }

    private nonisolated static func findPreviousContainer() throws -> GrantedContainer {
        let files = FileManager.default
        let root = URL(fileURLWithPath: dataContainersPath, isDirectory: true)
        guard files.fileExists(atPath: root.path) else {
            throw ShoquizContainerTransferError.unableToEnumerateContainers
        }

        let paths = try candidateContainerPaths(root: root)
        guard !paths.isEmpty else {
            throw ShoquizContainerTransferError.noExistingContainer
        }

        let currentPath = standardizedPath(currentContainerURL().path)
        let preferHotd0g = shouldPreferHotd0g()

        for path in paths.sorted() {
            guard standardizedPath(path) != currentPath else { continue }

            if preferHotd0g, let source = grantWithHotd0g(path: path) {
                return source
            }

            if #available(iOS 26.0, *) {
                let handle = worse_query(path, appGroupIdentifier, false, false)
                if handle >= 0 {
                    if containerIdentifier(at: path) == targetBundleIdentifier {
                        return GrantedContainer(path: path, worseQueryHandle: handle)
                    }
                    worse_query_release(handle)
                }
            }

            if !preferHotd0g, let source = grantWithHotd0g(path: path) {
                return source
            }
        }

        throw ShoquizContainerTransferError.noExistingContainer
    }

    private nonisolated static func grantWithHotd0g(path: String) -> GrantedContainer? {
        // The alternate route grants a path through FileProvider's
        // LocalStorage fid=<inode> namespace and works on iOS 15+.
        let grant = hd_fid_grant(path)
        guard (grant?["ok"] as? NSNumber)?.boolValue == true else {
            return nil
        }

        let grantedPath = (grant?["resolved"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? path
        guard containerIdentifier(at: grantedPath) == targetBundleIdentifier else {
            return nil
        }

        return GrantedContainer(path: grantedPath, worseQueryHandle: nil)
    }

    private nonisolated static func shouldPreferHotd0g() -> Bool {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return version.majorVersion > 27 ||
            (version.majorVersion == 27 &&
             (version.minorVersion > 2 ||
              (version.minorVersion == 2 && version.patchVersion > 1)))
    }

    private nonisolated static func candidateContainerPaths(root: URL) throws -> [String] {
        let maximumInode = try temporaryFileInode()
        if let paths = pathleak(root.path, maximumInode), !paths.isEmpty {
            return paths
        }

        // pathleak is retained for the iOS 26 route. If it is unavailable on an
        // older system, hotd0g can provide the same direct-child paths through
        // its fsgetpath inode sweep.
        let sweep = hd_inode_sweep(1_200_000, 10)
        let entries = sweep?["paths"] as? [NSDictionary] ?? []
        return entries.compactMap { entry in
            guard let path = entry["path"] as? String else { return nil }
            let parent = URL(fileURLWithPath: path).deletingLastPathComponent().path
            return standardizedPath(parent) == standardizedPath(root.path) ? path : nil
        }
    }

    private nonisolated static func temporaryFileInode() throws -> UInt64 {
        let files = FileManager.default
        let url = files.temporaryDirectory
            .appendingPathComponent("shoquiz-container-scan-\(UUID().uuidString)")
        defer { try? files.removeItem(at: url) }

        do {
            try Data([0]).write(to: url, options: .atomic)
            let attributes = try files.attributesOfItem(atPath: url.path)
            guard let inode = (attributes[.systemFileNumber] as? NSNumber)?.uint64Value,
                  inode > 0 else {
                throw ShoquizContainerTransferError.unableToEnumerateContainers
            }
            return inode
        } catch let error as ShoquizContainerTransferError {
            throw error
        } catch {
            throw ShoquizContainerTransferError.unableToEnumerateContainers
        }
    }

    private nonisolated static func currentContainerURL() -> URL {
        FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .deletingLastPathComponent()
    }

    private nonisolated static func standardizedPath(_ path: String) -> String {
        URL(fileURLWithPath: path).standardizedFileURL.path
    }

    private nonisolated static func containerIdentifier(at path: String) -> String? {
        var buffer = [CChar](repeating: 0, count: 512)
        let result = getxattr(
            path,
            "com.apple.containermanager.identifier",
            &buffer,
            buffer.count - 1,
            0,
            0
        )
        guard result > 0 else { return nil }

        return String(cString: buffer)
    }

    private nonisolated static func copyContainerContents(from source: URL, to destination: URL) throws {
        let files = FileManager.default
        let excludedRootItems: Set<String> = [
            "tmp",
            ".com.apple.mobile_container_manager.metadata.plist"
        ]

        let sourceItems = try files.contentsOfDirectory(
            at: source,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
            options: []
        )

        for sourceItem in sourceItems where !excludedRootItems.contains(sourceItem.lastPathComponent) {
            let destinationItem = destination.appendingPathComponent(sourceItem.lastPathComponent)
            if files.fileExists(atPath: destinationItem.path) {
                try files.removeItem(at: destinationItem)
            }
            try files.copyItem(at: sourceItem, to: destinationItem)
        }
    }
#endif
}

enum ShoquizAppRelauncher {
    static func restartAfterSuccessfulContainerTransfer() {
#if !targetEnvironment(macCatalyst)
        // iOS has no public relaunch API. A clean termination makes SideStore
        // installs reopen the files and UserDefaults copied from the old app.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) {
            Darwin.exit(0)
        }
#endif
    }
}

struct ShoquizContainerTransferButton: View {
    @State private var isTransferring = false
    @State private var statusMessage: String?
    @State private var showingConfirmation = false
    @State private var showingError = false

    var onboardingStyle = false

    var body: some View {
        VStack(alignment: .leading, spacing: onboardingStyle ? 10 : 6) {
            Button {
                showingConfirmation = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: isTransferring ? "arrow.triangle.2.circlepath" : "arrow.down.app")
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 24)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(isTransferring ? "Transferring…" : "Transfer Existing Shoquiz Data")
                            .font(.headline)
                        Text("Copy data from an installed Shoquiz app into this SideStore build.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.leading)
                    }

                    Spacer()

                    if isTransferring {
                        ProgressView()
                    } else {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isTransferring)

            if let statusMessage {
                Text(statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .confirmationDialog(
            "Transfer existing Shoquiz data?",
            isPresented: $showingConfirmation,
            titleVisibility: .visible
        ) {
            Button("Transfer") { transfer() }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("This replaces files in the current SideStore container with the data found for ido.Shoquiz-NiOS.")
        }
        .alert("Container Transfer Failed", isPresented: $showingError) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(statusMessage ?? "The container could not be transferred.")
        }
    }

    private func transfer() {
        guard !isTransferring else { return }

        isTransferring = true
        statusMessage = nil

        Task { @MainActor in
            do {
                _ = try await ShoquizContainerExporter.transferExistingContainer()
                statusMessage = "Transfer complete. Restarting Shoquiz…"
                ShoquizAppRelauncher.restartAfterSuccessfulContainerTransfer()
            } catch {
                isTransferring = false
                statusMessage = error.localizedDescription
                showingError = true
            }
        }
    }
}

struct ShoquizContainerTransferOnboardingPage: View {
    var body: some View {
        VStack(spacing: 20) {
            Spacer()

            Image(systemName: "arrow.down.app")
                .font(.system(size: 64))
                .foregroundStyle(Color.accentColor)

            Text("Bring over your Shoquiz data")
                .font(.title.bold())
                .multilineTextAlignment(.center)

            Text("If the App Store version or another Shoquiz install is still on this iPhone, you can copy its container into this SideStore build.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)

            ShoquizContainerTransferButton(onboardingStyle: true)
                .padding(.horizontal, 28)

            Text("Shoquiz will restart after a successful transfer.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            Spacer()
        }
        .padding(.vertical, 20)
    }
}
