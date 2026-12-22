//
//  OutputBuffer.swift
//  Git-Y
//
//  Created by kat on 11/25/26.
//


import Foundation

final class OutputBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()
    func append(_ d: Data) { lock.lock(); data.append(d); lock.unlock() }
    var value: String { lock.lock(); defer { lock.unlock() }; return String(decoding: data, as: UTF8.self) }
}

struct ShellResult {
    let status: Int32
    let output: String
}

func q(_ s: String) -> String {
    "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

enum Shell {
    @discardableResult
    static func run(
        _ command: String,
        in directory: URL?,
        environment: [String: String] = [:],
        onOutput: @escaping @Sendable (String) -> Void = { _ in }
    ) async -> ShellResult {
        await withCheckedContinuation { cont in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/zsh")
            p.arguments = ["-lc", command]
            p.currentDirectoryURL = directory
            var env = ProcessInfo.processInfo.environment
            env["GIT_TERMINAL_PROMPT"] = "0"
            for (k, v) in environment { env[k] = v }
            p.environment = env

            let pipe = Pipe()
            p.standardOutput = pipe
            p.standardError = pipe
            let buffer = OutputBuffer()

            pipe.fileHandleForReading.readabilityHandler = { h in
                let d = h.availableData
                guard !d.isEmpty else { return }
                buffer.append(d)
                onOutput(String(decoding: d, as: UTF8.self))
            }
            p.terminationHandler = { proc in
                pipe.fileHandleForReading.readabilityHandler = nil
                if let rest = try? pipe.fileHandleForReading.readToEnd(), !rest.isEmpty {
                    buffer.append(rest)
                    onOutput(String(decoding: rest, as: UTF8.self))
                }
                cont.resume(returning: ShellResult(status: proc.terminationStatus, output: buffer.value))
            }
            do { try p.run() }
            catch { cont.resume(returning: ShellResult(status: -1, output: "\(error)")) }
        }
    }
}
