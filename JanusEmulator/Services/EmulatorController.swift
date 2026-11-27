import Foundation

/// Starts and stops the emulator (SDD §6.2). Shared by the app and the janus-mcp server.
struct EmulatorController: Sendable {
    let paths: Paths
    var avdName: String = JanusConfig.targetAVD

    enum State: String, Sendable { case stopped, booting, running }

    struct Status: Sendable {
        var state: State
        var serial: String?
        var rooted = false
        var androidVersion: String?
        var magiskVersion: String?
    }

    func device() async -> ADB? { await ADB.findEmulator(paths: paths, avdName: avdName) }

    /// Is an emulator process for this AVD alive (even before adb sees it)?
    func processRunning() async -> Bool {
        let r = await ProcessRunner.run(URL(filePath: "/usr/bin/pgrep"), ["-f", "(emulator|qemu-system)[^ ]* .*-avd \(avdName)( |$)"], timeout: 5)
        return r.succeeded
    }

    func status() async -> Status {
        guard let adb = await device() else {
            return Status(state: await processRunning() ? .booting : .stopped)
        }
        guard await adb.isBooted() else { return Status(state: .booting, serial: adb.serial) }
        let version = await adb.shell("getprop ro.build.version.release", timeout: 10).output
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let rooted = await adb.hasRoot()
        let magisk = rooted ? await adb.su("magisk -v", timeout: 10).output.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        return Status(state: .running, serial: adb.serial, rooted: rooted,
                      androidVersion: version.isEmpty ? nil : version, magiskVersion: magisk)
    }

    /// Launches the emulator detached so it outlives the app / MCP process. Cold boot, never snapshots.
    func start(headless: Bool = false) async throws {
        guard FileManager.default.isExecutableFile(atPath: paths.emulator.path) else {
            throw StepError.failed("The Android Emulator isn’t installed. Run setup in Janus Emulator first.")
        }
        if await processRunning() { return }

        var args = ["-avd", avdName] + JanusConfig.emulatorFlags
        if avdName == JanusConfig.avdName, FileManager.default.fileExists(atPath: paths.patchedRamdisk.path) {
            args += ["-ramdisk", paths.patchedRamdisk.path]
        }
        if headless { args += ["-no-window", "-no-audio", "-gpu", "swiftshader_indirect"] }
        // Route all emulator TCP traffic through the configured proxy (see TrafficProxy).
        args += TrafficProxy.emulatorArguments(TrafficProxy.load(paths))

        try FileManager.default.createDirectory(at: paths.logs, withIntermediateDirectories: true)
        let logURL = paths.logs.appending(path: "emulator.log")
        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        let log = try FileHandle(forWritingTo: logURL)

        _ = await ProcessRunner.run(paths.adb, ["start-server"], environment: paths.environment, timeout: 20)

        let process = Process()
        process.executableURL = paths.emulator
        process.arguments = args
        process.environment = paths.environment
        process.standardOutput = log
        process.standardError = log
        process.standardInput = FileHandle.nullDevice
        try process.run()
    }

    /// Re-applies the Android-level proxy and QUIC block (they don't survive a reboot).
    @discardableResult
    func applyProxy(to adb: ADB) async -> [String] {
        await TrafficProxy.applyLive(TrafficProxy.load(paths), adb: adb)
    }

    /// Waits for the emulator to appear in adb and finish booting.
    func waitUntilBooted(timeout: TimeInterval = JanusConfig.bootTimeout) async throws -> ADB {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            try Task.checkCancellation()
            if let adb = await device(), await adb.isBooted() { return adb }
            guard await processRunning() else {
                throw StepError.failed("The emulator exited during boot. See \(paths.logs.appending(path: "emulator.log").path).")
            }
            try await Task.sleep(for: .seconds(2))
        }
        throw StepError.failed("The emulator didn’t boot within \(Int(timeout)) s.")
    }

    /// Clean shutdown (same order as launch.sh): sync → power off → wait 60 s → `emu kill`.
    func stop() async {
        guard let adb = await device() else { return }
        _ = await adb.shell("sync", timeout: 20)
        let su = await adb.su("setprop sys.powerctl shutdown", timeout: 10)
        if !su.succeeded { _ = await adb.shell("reboot -p", timeout: 10) }
        for _ in 0..<60 {
            if !(await processRunning()) { return }
            try? await Task.sleep(for: .seconds(1))
        }
        _ = await adb.run(["emu", "kill"], timeout: 10)
    }
}
