import Foundation
import Darwin

enum ShoquizContainerImportError: LocalizedError {
    case unsupportedOS
    case missingAppGroup
    case inodeScanFailed
    case containerNotFound(String)
    case accessFailed(String)
    case copyFailed(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedOS:
            return "Direct Shoquiz container import requires iOS 26 or later."
        case .missingAppGroup:
            return "Shoquiz 2 does not have an accessible App Group. Reinstall it with its App Group entitlement intact."
        case .inodeScanFailed:
            return "Shoquiz 2 could not scan the installed app containers."
        case .containerNotFound(let bundleIdentifier):
            return "The installed app container for \(bundleIdentifier) could not be found. Open Shoquiz once, then try again."
        case .accessFailed(let path):
            return "Shoquiz 2 could not access the Shoquiz container at \(path)."
        case .copyFailed(let reason):
            return "Shoquiz data could not be imported: \(reason)"
        }
    }
}

enum ShoquizContainerImporter {
    static let shoquizBundleIdentifier = "ido.Shoquiz-NiOS"

    // fsgetpath returns the canonical /private form on current iOS releases. The
    // second form is retained for devices where the syscall reports /var instead.
    private static let applicationContainerRoots = [
        "/private/var/mobile/Containers/Data/Application",
        "/var/mobile/Containers/Data/Application"
    ]

    static func copyAppData(for bundleIdentifier: String, into destination: URL) async throws {
        guard #available(iOS 26.0, *) else {
            throw ShoquizContainerImportError.unsupportedOS
        }
        guard bundleIdentifier == shoquizBundleIdentifier else {
            throw ShoquizContainerImportError.containerNotFound(bundleIdentifier)
        }

        guard let groupIdentifier = LCSharedUtils.appGroupID(),
              !groupIdentifier.isEmpty,
              groupIdentifier != "Unknown" else {
            throw ShoquizContainerImportError.missingAppGroup
        }

        try await Task.detached(priority: .utility) {
            let source = try findContainer(bundleIdentifier: bundleIdentifier, groupIdentifier: groupIdentifier)
            try copyContents(from: source, to: destination, groupIdentifier: groupIdentifier)
        }.value
    }

    private static func findContainer(bundleIdentifier: String, groupIdentifier: String) throws -> URL {
        let maxInode = try inodeUpperBound()

        for root in applicationContainerRoots {
            let paths = pathleak(root, maxInode) ?? []

            for path in paths {
                let handle = worse_query(path, groupIdentifier, false, false)
                guard handle >= 0 else { continue }

                let identifier = containerIdentifier(atPath: path)
                worse_query_release(handle)

                if identifier == bundleIdentifier {
                    return URL(fileURLWithPath: path, isDirectory: true)
                }
            }

            // A successful scan with no matching identifier is definitive for
            // this spelling of the root, so do not scan the same volume twice.
            if !paths.isEmpty {
                break
            }
        }

        throw ShoquizContainerImportError.containerNotFound(bundleIdentifier)
    }

    private static func copyContents(from source: URL, to destination: URL, groupIdentifier: String) throws {
        let handle = worse_query(source.path, groupIdentifier, false, false)
        guard handle >= 0 else {
            throw ShoquizContainerImportError.accessFailed(source.path)
        }
        defer { worse_query_release(handle) }

        let fileManager = FileManager.default
        do {
            try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)
            let children = try fileManager.contentsOfDirectory(
                at: source,
                includingPropertiesForKeys: nil,
                options: []
            )

            for child in children {
                let target = destination.appendingPathComponent(child.lastPathComponent, isDirectory: child.hasDirectoryPath)
                if fileManager.fileExists(atPath: target.path) {
                    try fileManager.removeItem(at: target)
                }
                try fileManager.copyItem(at: child, to: target)
            }
        } catch {
            throw ShoquizContainerImportError.copyFailed(error.localizedDescription)
        }
    }

    private static func containerIdentifier(atPath path: String) -> String? {
        let attribute = "com.apple.containermanager.identifier"
        var bytes = [UInt8](repeating: 0, count: 512)
        let length = bytes.withUnsafeMutableBytes { buffer in
            getxattr(path, attribute, buffer.baseAddress, buffer.count - 1, 0, 0)
        }
        guard length > 0 else { return nil }
        return String(bytes: bytes.prefix(length), encoding: .utf8)?
            .split(separator: "\0", maxSplits: 1, omittingEmptySubsequences: false)
            .first
            .map(String.init)
    }

    private static func inodeUpperBound() throws -> UInt64 {
        let fileManager = FileManager.default
        let baseline = fileManager.temporaryDirectory.appendingPathComponent(".shoquiz2-inode-\(UUID().uuidString)")
        do {
            try Data([0]).write(to: baseline, options: .atomic)
            defer { try? fileManager.removeItem(at: baseline) }

            var info = stat()
            guard stat(baseline.path, &info) == 0, info.st_ino > 0 else {
                throw ShoquizContainerImportError.inodeScanFailed
            }
            return UInt64(info.st_ino)
        } catch let error as ShoquizContainerImportError {
            throw error
        } catch {
            throw ShoquizContainerImportError.inodeScanFailed
        }
    }
}
