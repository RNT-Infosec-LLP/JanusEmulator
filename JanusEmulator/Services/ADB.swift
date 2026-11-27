import Foundation

/// Talks to the app's own emulator through adb. Always targets one serial, never "the first device" (SDD §6.2).
struct ADB: Sendable {
    let paths: Paths
    let serial: String

    // MARK: Finding the device

    /// The serial (e.g. `emulator-5554`) of the running emulator whose AVD is `avdName`, if any.
    static func findEmulator(paths: Paths, avdName: String = JanusConfig.targetAVD) async -> ADB? {
        guard FileManager.default.isExecutableFile(atPath: paths.adb.path) else { return nil }
        let list = await ProcessRunner.run(paths.adb, ["devices"], environment: paths.environment, timeout: 15)
        for serial in parseDevices(list.output) where serial.hasPrefix("emulator-") {
            let name = await ProcessRunner.run(paths.adb, ["-s", serial, "emu", "avd", "name"],
                                               environment: paths.environment, timeout: 10)
            let first = name.output.split(whereSeparator: \.isNewline).first
                .map { $0.trimmingCharacters(in: .whitespaces) }
            if first == avdName { return ADB(paths: paths, serial: serial) }
        }
        return nil
    }

    /// Serials in state `device` from `adb devices` output.
    static func parseDevices(_ output: String) -> [String] {
        output.split(whereSeparator: \.isNewline).compactMap { line in
            let parts = line.split(whereSeparator: { $0 == "\t" || $0 == " " })
            return parts.count >= 2 && parts[1] == "device" ? String(parts[0]) : nil
        }
    }

    // MARK: Commands

    func run(_ args: [String], timeout: TimeInterval = 60) async -> ProcessRunner.Result {
        await ProcessRunner.run(paths.adb, ["-s", serial] + args, environment: paths.environment, timeout: timeout)
    }

    /// Runs a command in the device shell. The string is interpreted by the device's `sh`.
    func shell(_ command: String, timeout: TimeInterval = 60) async -> ProcessRunner.Result {
        let result = await run(["shell", command], timeout: timeout)
        return ProcessRunner.Result(exitCode: result.exitCode,
                                    output: result.output.replacingOccurrences(of: "\r", with: ""),
                                    timedOut: result.timedOut)
    }

    /// Runs a command as root through Magisk's `su`.
    func su(_ command: String, timeout: TimeInterval = 60) async -> ProcessRunner.Result {
        await shell("su -c \(command.shellQuoted)", timeout: timeout)
    }

    // MARK: Queries

    func isBooted() async -> Bool {
        await shell("getprop sys.boot_completed", timeout: 10).output.trimmingCharacters(in: .whitespacesAndNewlines) == "1"
    }

    /// True once `su` works for the shell user. Times out quickly so a pending Grant prompt doesn't hang us.
    func hasRoot() async -> Bool {
        await su("id", timeout: 15).output.contains("uid=0(root)")
    }

    func installedPackages() async -> Set<String> {
        let out = await shell("pm list packages", timeout: 30).output
        return Set(out.split(whereSeparator: \.isNewline).compactMap { line in
            line.hasPrefix("package:") ? String(line.dropFirst("package:".count)) : nil
        })
    }

    // MARK: Actions

    func waitForBoot(timeout: TimeInterval = JanusConfig.bootTimeout) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        _ = await run(["wait-for-device"], timeout: timeout)
        while Date() < deadline {
            try Task.checkCancellation()
            if await isBooted() { return }
            try await Task.sleep(for: .seconds(2))
        }
        throw StepError.failed("The emulator didn’t finish booting within \(Int(timeout)) s.")
    }

    /// Reboots and waits until Android and Magisk are back up.
    func rebootAndWait(log: @Sendable (String) -> Void) async throws {
        log("Rebooting the emulator…")
        _ = await su("reboot", timeout: 10)
        // Wait for adb to drop the device so we don't see the old boot_completed=1.
        try await Task.sleep(for: .seconds(8))
        try await waitForBoot()
        for _ in 0..<15 {
            if await hasRoot() { log("Back up with root."); return }
            try await Task.sleep(for: .seconds(2))
        }
        throw StepError.failed("The emulator rebooted but root isn’t available yet.")
    }
}
