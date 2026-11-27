import Foundation

/// Runs child processes with argument arrays (never a shell string). SDD §4.5.
enum ProcessRunner {
    struct Result: Sendable {
        let exitCode: Int32
        /// stdout and stderr interleaved
        let output: String
        var timedOut = false
        var succeeded: Bool { exitCode == 0 && !timedOut }
    }

    /// Runs to completion and collects output. `timeout` kills the process (SIGTERM) when it runs too long.
    static func run(_ executable: URL, _ arguments: [String] = [],
                    environment: [String: String]? = nil,
                    stdin: String? = nil,
                    timeout: TimeInterval? = nil) async -> Result {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = executable
                process.arguments = arguments
                if let environment { process.environment = environment }

                let pipe = Pipe()
                process.standardOutput = pipe
                process.standardError = pipe
                let input = Pipe()
                process.standardInput = input

                do {
                    try process.run()
                } catch {
                    continuation.resume(returning: Result(exitCode: -1, output: error.localizedDescription))
                    return
                }
                if let stdin { input.fileHandleForWriting.write(Data(stdin.utf8)) }
                try? input.fileHandleForWriting.close()

                let killer = TimeoutFlag()
                if let timeout {
                    DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                        if process.isRunning { killer.fired = true; process.terminate() }
                    }
                }

                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                continuation.resume(returning: Result(exitCode: process.terminationStatus,
                                                      output: String(decoding: data, as: UTF8.self),
                                                      timedOut: killer.fired))
            }
        }
    }

    private final class TimeoutFlag: @unchecked Sendable {
        var fired = false
    }
}

extension String {
    /// Single-quotes a string for a POSIX shell (used for commands sent through `adb shell`).
    var shellQuoted: String { "'" + replacingOccurrences(of: "'", with: "'\\''") + "'" }
}
