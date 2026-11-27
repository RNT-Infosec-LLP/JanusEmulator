import Foundation
import Darwin

/// The ordered pipeline (SDD §5 and §6). The SDK installers (Java → system image) are still check-only.
enum Steps {
    static let all: [any PipelineStep] = [
        HostStep(), JavaStep(), CmdlineToolsStep(), LicensesStep(), PlatformToolsStep(),
        EmulatorBinaryStep(), SystemImageStep(), MagiskAPKStep(), PayloadStep(),
        CreateAVDStep(), PatchRamdiskStep(), FirstBootStep(), MagiskAppStep(), RootGrantStep(),
        InstallAPKsStep(), InstallModulesStep(), VerifyStep(),
    ]

    static func steps(for variant: EmulatorVariant) -> [any PipelineStep] {
        all.filter { $0.variants.contains(variant) }
    }
}

private let rootedOnly: Set<EmulatorVariant> = [.rooted]

private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }
private func executable(_ url: URL) -> Bool { FileManager.default.isExecutableFile(atPath: url.path) }

// MARK: - Prerequisites

struct HostStep: PipelineStep {
    let id = "host"
    let title = "This Mac"
    let subtitle = "Apple silicon (M1–M6), virtualization, 20 GB free"
    let symbol = "desktopcomputer"
    let group = StepGroup.prerequisites

    func check(_ ctx: StepContext) async -> CheckResult {
        // Any Apple silicon chip works (M1 through M6, including Pro/Max/Ultra): the arm64 system image
        // runs on Hypervisor.framework, which every M-series Mac supports.
        guard sysctlInt("hw.optional.arm64") == 1 else { return .blocked("Needs an Apple silicon Mac (M1 or newer).") }
        guard sysctlInt("kern.hv_support") == 1 else { return .blocked("Virtualization isn’t available.") }
        let values = try? ctx.paths.home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        let free = values?.volumeAvailableCapacityForImportantUsage ?? 0
        let gb = Double(free) / 1_000_000_000
        guard free >= JanusConfig.minFreeDiskBytes else {
            return .blocked(String(format: "Only %.0f GB free. Free up at least 20 GB.", gb))
        }
        let ramGB = ProcessInfo.processInfo.physicalMemory / 1_073_741_824
        return .satisfied(String(format: "%@ · %llu GB RAM · %.0f GB free", Self.chipName, ramGB, gb))
    }

    /// e.g. "Apple M1", "Apple M4 Pro", "Apple M6".
    static var chipName: String {
        var size = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        guard size > 0 else { return "Apple silicon" }
        var buffer = [CChar](repeating: 0, count: size)
        sysctlbyname("machdep.cpu.brand_string", &buffer, &size, nil, 0)
        return String(cString: buffer)
    }

    func perform(_ ctx: StepContext) async throws {
        throw StepError.failed("This Mac can’t run the emulator. See the step details.")
    }

    private func sysctlInt(_ name: String) -> Int32 {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        return sysctlbyname(name, &value, &size, nil, 0) == 0 ? value : 0
    }
}

struct JavaStep: PipelineStep {
    let id = "java"
    let title = "Java 17"
    let subtitle = "Needed by the Android SDK tools"
    let symbol = "cup.and.saucer.fill"
    let group = StepGroup.prerequisites

    func check(_ ctx: StepContext) async -> CheckResult {
        guard let java = ctx.paths.java else { return .missing("No JDK 17 or newer found.") }
        let result = await ProcessRunner.run(java, ["-version"])
        guard result.succeeded, let major = Self.majorVersion(result.output) else {
            return .missing("Java didn’t run.")
        }
        return major >= JanusConfig.minJavaMajor ? .satisfied("JDK \(major) · \(ctx.paths.javaHome?.path.contains("homebrew") == true ? "Homebrew" : "installed")") : .missing("Java \(major) is too old.")
    }

    /// Parses `openjdk version "17.0.12"` or `java version "1.8.0_401"`.
    static func majorVersion(_ output: String) -> Int? {
        guard let start = output.firstIndex(of: "\"") else { return nil }
        let rest = output[output.index(after: start)...]
        guard let end = rest.firstIndex(of: "\"") else { return nil }
        let parts = rest[..<end].split(separator: ".")
        guard let first = parts.first.flatMap({ Int($0) }) else { return nil }
        return first == 1 ? parts.dropFirst().first.flatMap { Int($0) } : first
    }
}

struct CmdlineToolsStep: PipelineStep {
    let id = "cmdline-tools"
    let title = "Android SDK tools"
    let subtitle = "sdkmanager and avdmanager"
    let symbol = "hammer.fill"
    let group = StepGroup.prerequisites

    func check(_ ctx: StepContext) async -> CheckResult {
        executable(ctx.paths.sdkmanager) && executable(ctx.paths.avdmanager)
            ? .satisfied(nil) : .missing("cmdline-tools aren’t installed.")
    }
}

struct LicensesStep: PipelineStep {
    let id = "licenses"
    let title = "SDK licenses"
    let subtitle = "Accepted by you, once"
    let symbol = "doc.text.fill"
    let group = StepGroup.prerequisites

    func check(_ ctx: StepContext) async -> CheckResult {
        exists(ctx.paths.sdkRoot.appending(path: "licenses/android-sdk-license"))
            ? .satisfied(nil) : .missing("Android SDK license not accepted yet.")
    }
}

struct PlatformToolsStep: PipelineStep {
    let id = "platform-tools"
    let title = "Platform tools"
    let subtitle = "adb"
    let symbol = "cable.connector"
    let group = StepGroup.prerequisites

    func check(_ ctx: StepContext) async -> CheckResult {
        executable(ctx.paths.adb) ? .satisfied(nil) : .missing("adb isn’t installed.")
    }
}

struct EmulatorBinaryStep: PipelineStep {
    let id = "emulator"
    let title = "Android Emulator"
    let subtitle = "QEMU-based emulator"
    let symbol = "cpu.fill"
    let group = StepGroup.prerequisites

    func check(_ ctx: StepContext) async -> CheckResult {
        executable(ctx.paths.emulator) ? .satisfied(nil) : .missing("The emulator isn’t installed.")
    }
}

struct SystemImageStep: PipelineStep {
    let id = "system-image"
    let title = "System image"
    let subtitle = "\(JanusConfig.androidVersion) · Google Play · arm64"
    let symbol = "shippingbox.fill"
    let group = StepGroup.prerequisites

    func check(_ ctx: StepContext) async -> CheckResult {
        let dir = ctx.paths.systemImage
        guard exists(dir.appending(path: "system.img")), exists(dir.appending(path: "source.properties")) else {
            return .missing("System image isn’t downloaded.")
        }
        // The stock ramdisk is the source for patching. A `.orig` backup means the shared image was patched by hand.
        let hasStock = exists(dir.appending(path: "ramdisk.img.orig")) || exists(dir.appending(path: "ramdisk.img"))
        return hasStock ? .satisfied(nil) : .missing("ramdisk.img is missing.")
    }
}

struct MagiskAPKStep: PipelineStep {
    let id = "magisk-apk"
    let title = "Magisk \(JanusConfig.magiskVersion)"
    let subtitle = "Downloaded from the official release"
    let symbol = "wand.and.stars"
    let group = StepGroup.prerequisites
    var variants: Set<EmulatorVariant> { rootedOnly }

    func check(_ ctx: StepContext) async -> CheckResult {
        guard exists(ctx.paths.magiskAPK) else { return .missing("Magisk isn’t downloaded yet.") }
        guard (try? Downloader.sha256(of: ctx.paths.magiskAPK)) == JanusConfig.magiskSHA256 else {
            return .missing("The downloaded Magisk APK doesn’t match the official release.")
        }
        return .satisfied("Checksum verified")
    }

    func perform(_ ctx: StepContext) async throws {
        try await Downloader.download(JanusConfig.magiskURL, to: ctx.paths.magiskAPK,
                                      sha256: JanusConfig.magiskSHA256, log: ctx.log)
    }
}

struct PayloadStep: PipelineStep {
    let id = "payload"
    let title = "Bundled apps & modules"
    let subtitle = "Shipped inside Janus Emulator"
    let symbol = "archivebox.fill"
    let group = StepGroup.prerequisites

    func check(_ ctx: StepContext) async -> CheckResult {
        guard let root = Payload.root, FileManager.default.fileExists(atPath: root.path) else {
            return .blocked("The app bundle has no Payload folder. Reinstall the app.")
        }
        let apks = Payload.apks.count, modules = Payload.modules.count
        // An empty payload is valid: source builds ship none until you add your own files.
        guard apks > 0 || modules > 0 else { return .satisfied("None bundled. Add files to Payload/ and rebuild") }
        return .satisfied("\(apks) apps · \(modules) modules")
    }

    func perform(_ ctx: StepContext) async throws {
        throw StepError.failed("The app bundle is damaged. Reinstall Janus Emulator.")
    }
}

/// Files bundled from the repo's Payload/ folder.
enum Payload {
    static var root: URL? { Bundle.main.resourceURL?.appending(path: "Payload") }
    static var apks: [URL] { files(in: "APK", ext: "apk") }
    static var modules: [URL] { files(in: "Modules", ext: "zip") }

    private static func files(in sub: String, ext: String) -> [URL] {
        guard let dir = root?.appending(path: sub),
              let items = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        else { return [] }
        return items.filter { $0.pathExtension.lowercased() == ext }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}

// MARK: - Emulator setup

struct CreateAVDStep: PipelineStep {
    let id = "create-avd"
    let title = "Create emulator"
    var subtitle: String { "\(JanusConfig.deviceDisplayName) · \(JanusConfig.ramMB / 1024) GB RAM · \(JanusConfig.cpuCores) cores" }
    let symbol = "iphone.gen3"
    let group = StepGroup.emulator

    func check(_ ctx: StepContext) async -> CheckResult {
        let name = ctx.variant.avdName
        return exists(ctx.paths.avdConfig(name)) ? .satisfied(name) : .missing("\(name) doesn’t exist yet.")
    }

    func perform(_ ctx: StepContext) async throws {
        try await AVDCreator.create(name: ctx.variant.avdName, paths: ctx.paths, log: ctx.log)
    }
}

struct PatchRamdiskStep: PipelineStep {
    let id = "patch-ramdisk"
    let title = "Root with Magisk"
    let subtitle = "Patched ramdisk, kept per emulator"
    let symbol = "lock.open.fill"
    let group = StepGroup.emulator
    var variants: Set<EmulatorVariant> { rootedOnly }

    func check(_ ctx: StepContext) async -> CheckResult {
        exists(ctx.paths.patchedRamdisk) ? .satisfied(nil) : .missing("Ramdisk isn’t patched yet.")
    }

    /// Boots the emulator stock once, patches the ramdisk on it with magiskboot, then shuts it down
    /// so the next boot uses the patched copy (SDD §6.1).
    func perform(_ ctx: StepContext) async throws {
        guard exists(ctx.paths.magiskAPK) else { throw StepError.failed("Download Magisk first.") }
        let controller = EmulatorController(paths: ctx.paths, avdName: ctx.variant.avdName)
        ctx.log("Booting \(ctx.variant.avdName) stock to patch its ramdisk…")
        ctx.progress(0.1)
        try await controller.start()
        let adb = try await controller.waitUntilBooted()
        ctx.progress(0.5)
        try await MagiskPatcher.patch(adb: adb, paths: ctx.paths, log: ctx.log)
        ctx.progress(0.8)
        ctx.log("Shutting down the stock boot…")
        await controller.stop()
        ctx.progress(1)
    }
}

// MARK: - Steps that talk to the running emulator

/// Finds the app's emulator, or explains why a device step can't check yet.
private func device(_ ctx: StepContext) async -> ADB? {
    await ADB.findEmulator(paths: ctx.paths, avdName: ctx.variant.avdName)
}

private func requireRootedDevice(_ ctx: StepContext) async throws -> ADB {
    guard let adb = await device(ctx) else { throw StepError.failed("\(ctx.variant.avdName) isn’t running.") }
    guard await adb.isBooted() else { throw StepError.failed("The emulator is still booting.") }
    guard await adb.hasRoot() else { throw StepError.failed("Root isn’t granted to the shell yet. Tap Grant in the emulator.") }
    return adb
}

struct FirstBootStep: PipelineStep {
    let id = "first-boot", title = "First boot", subtitle = "Cold boot and wait for Android", symbol = "power"
    let group = StepGroup.emulator

    func check(_ ctx: StepContext) async -> CheckResult {
        guard let adb = await device(ctx) else { return .missing("Emulator isn’t running.") }
        return await adb.isBooted() ? .satisfied(adb.serial) : .missing("Emulator is booting…")
    }

    func perform(_ ctx: StepContext) async throws {
        let controller = EmulatorController(paths: ctx.paths, avdName: ctx.variant.avdName)
        let rooted = ctx.variant == .rooted && exists(ctx.paths.patchedRamdisk)
        ctx.log("$ emulator -avd \(ctx.variant.avdName) \(JanusConfig.emulatorFlags.joined(separator: " "))\(rooted ? " -ramdisk ramdisk-magisk.img" : "")")
        try await controller.start()
        let adb = try await controller.waitUntilBooted()
        await controller.applyProxy(to: adb).forEach(ctx.log)
        ctx.log("Booted: \(adb.serial)")
    }
}

struct MagiskAppStep: PipelineStep {
    static let package = "com.topjohnwu.magisk"
    let id = "magisk-app", title = "Magisk app", subtitle = "Installed on the emulator", symbol = "app.badge.fill"
    let group = StepGroup.emulator
    var variants: Set<EmulatorVariant> { rootedOnly }

    func check(_ ctx: StepContext) async -> CheckResult {
        guard let adb = await device(ctx) else { return .missing("Runs once the emulator is up.") }
        return await adb.installedPackages().contains(Self.package) ? .satisfied(nil) : .missing("Magisk app isn’t installed.")
    }

    func perform(_ ctx: StepContext) async throws {
        guard let adb = await device(ctx), await adb.isBooted() else {
            throw StepError.failed("\(ctx.variant.avdName) isn’t running.")
        }
        ctx.log("$ adb install -r \(JanusConfig.magiskFileName)")
        let result = await adb.run(["install", "-r", ctx.paths.magiskAPK.path], timeout: 300)
        guard result.succeeded, result.output.contains("Success") else {
            throw StepError.failed("Couldn’t install Magisk: \(result.output.lastLine)")
        }
    }
}

struct RootGrantStep: PipelineStep {
    let id = "root-grant", title = "Grant root", subtitle = "Root for adb shell, set at every boot", symbol = "hand.tap.fill"
    let group = StepGroup.emulator
    var variants: Set<EmulatorVariant> { rootedOnly }

    func check(_ ctx: StepContext) async -> CheckResult {
        guard let adb = await device(ctx) else { return .missing("Runs once the emulator is up.") }
        return await adb.hasRoot() ? .satisfied("uid=0(root)") : .missing("Shell doesn’t have root yet.")
    }

    /// The patched ramdisk grants root to adb shell at boot_completed (see MagiskPatcher), so this
    /// normally succeeds within seconds. If it doesn't (an older patched ramdisk), Magisk's prompt
    /// appears in the emulator window and we wait for a tap, then store a permanent policy (SDD §6.3).
    func perform(_ ctx: StepContext) async throws {
        guard let adb = await device(ctx), await adb.isBooted() else {
            throw StepError.failed("\(ctx.variant.avdName) isn’t running.")
        }
        // magiskd needs a moment after boot before it answers su.
        try await Task.sleep(for: .seconds(5))
        ctx.log("Waiting for root. If Magisk shows a prompt in the emulator window, tap “Grant”.")
        let deadline = Date().addingTimeInterval(120)
        var granted = false
        while Date() < deadline, !granted {
            try Task.checkCancellation()
            // su blocks while the prompt is open, so give it time to be answered.
            granted = await adb.su("id", timeout: 30).output.contains("uid=0(root)")
            if !granted { try await Task.sleep(for: .seconds(3)) }
        }
        guard granted else {
            throw StepError.failed("Root wasn’t granted. In the emulator, open Magisk → Superuser, allow “Shell”, then run Set Up again.")
        }
        let policy = await adb.su("magisk --sqlite \"REPLACE INTO policies (uid,policy,until,logging,notification) VALUES(2000,2,0,1,0)\"", timeout: 15)
        ctx.log(policy.succeeded ? "Root granted to the shell permanently." : "Root granted (couldn’t store the permanent policy: \(policy.output.lastLine)).")
    }
}

/// Installs every APK in Payload/APK and confirms each package is on the device.
struct InstallAPKsStep: PipelineStep {
    let id = "install-apks", title = "Install apps"
    var subtitle: String { "\(Payload.apks.count) bundled APKs" }
    let symbol = "square.and.arrow.down.fill"
    let group = StepGroup.emulator

    /// (apk, package name or nil if the manifest couldn't be read)
    static func bundled() async -> [(URL, String?)] {
        var out: [(URL, String?)] = []
        for apk in Payload.apks { out.append((apk, try? await APKManifest.packageName(of: apk))) }
        return out
    }

    func check(_ ctx: StepContext) async -> CheckResult {
        guard let adb = await device(ctx) else { return .missing("Runs once the emulator is up.") }
        let installed = await adb.installedPackages()
        let missing = await Self.bundled().filter { _, pkg in pkg.map { !installed.contains($0) } ?? true }
        if missing.isEmpty { return .satisfied("\(Payload.apks.count) of \(Payload.apks.count) apps installed") }
        return .missing("Not installed: " + missing.map { $0.0.deletingPathExtension().lastPathComponent }.joined(separator: ", "))
    }

    func perform(_ ctx: StepContext) async throws {
        guard let adb = await device(ctx), await adb.isBooted() else {
            throw StepError.failed("\(ctx.variant.avdName) isn’t running.")
        }
        let installed = await adb.installedPackages()
        let todo = await Self.bundled().filter { _, pkg in pkg.map { !installed.contains($0) } ?? true }
        for (index, item) in todo.enumerated() {
            try Task.checkCancellation()
            let (apk, pkg) = item
            ctx.progress(Double(index) / Double(todo.count))
            ctx.log("$ adb install -r -g \(apk.lastPathComponent)\(pkg.map { "  (\($0))" } ?? "")")
            // -r: replace if present, -g: grant all runtime permissions.
            let result = await adb.run(["install", "-r", "-g", apk.path], timeout: 300)
            result.output.split(whereSeparator: \.isNewline).suffix(3).forEach { ctx.log(String($0)) }
            guard result.succeeded, result.output.contains("Success") else {
                let reason = result.output.split(whereSeparator: \.isNewline).last.map(String.init) ?? "unknown error"
                throw StepError.failed("Couldn’t install \(apk.lastPathComponent): \(reason)")
            }
        }
        ctx.progress(1)
    }
}

/// Installs every module in Payload/Modules with Magisk, turns on Zygisk when a module ships
/// Zygisk libraries, reboots once, and confirms every module is active.
struct InstallModulesStep: PipelineStep {
    let id = "install-modules", title = "Install modules"
    var subtitle: String { "\(Payload.modules.count) Magisk modules" }
    let symbol = "puzzlepiece.extension.fill"
    let group = StepGroup.emulator
    var variants: Set<EmulatorVariant> { rootedOnly }

    private static let remoteDir = "/data/local/tmp/janus"

    static func bundled(_ ctx: StepContext) async -> [ModuleInfo] {
        let cache = ModuleIDCache(appSupport: ctx.paths.appSupport)
        var out: [ModuleInfo] = []
        for zip in Payload.modules { out.append(await MagiskModules.info(for: zip, cache: cache)) }
        return out
    }

    func check(_ ctx: StepContext) async -> CheckResult {
        guard let adb = await device(ctx), await adb.hasRoot() else { return .missing("Runs once the emulator has root.") }
        let modules = await Self.bundled(ctx)
        if modules.contains(where: \.needsZygisk), !(await MagiskModules.zygiskEnabled(adb)) {
            return .missing("Zygisk is off. Zygisk modules can’t load.")
        }
        let states = await MagiskModules.deviceStates(adb)
        var problems: [String] = []
        for m in modules {
            let name = m.zip.deletingPathExtension().lastPathComponent
            switch m.id.flatMap({ states[$0] }) ?? .notInstalled {
            case .active: continue
            case .pendingReboot: problems.append("\(name) (needs reboot)")
            case .disabled: problems.append("\(name) (disabled)")
            case .notInstalled: problems.append(name)
            }
        }
        if problems.isEmpty {
            let zygisk = modules.contains(where: \.needsZygisk) ? " · Zygisk on" : ""
            return .satisfied("\(modules.count) of \(modules.count) modules active\(zygisk)")
        }
        return .missing("Not active: " + problems.joined(separator: ", "))
    }

    func perform(_ ctx: StepContext) async throws {
        let adb = try await requireRootedDevice(ctx)
        let cache = ModuleIDCache(appSupport: ctx.paths.appSupport)
        let modules = await Self.bundled(ctx)
        var needsReboot = false

        if modules.contains(where: \.needsZygisk), !(await MagiskModules.zygiskEnabled(adb)) {
            ctx.log("Turning on Zygisk (needed by \(modules.filter(\.needsZygisk).map { $0.zip.lastPathComponent }.joined(separator: ", ")))")
            let r = await adb.su("magisk --sqlite \"REPLACE INTO settings (key,value) VALUES('zygisk',1)\"", timeout: 15)
            guard r.succeeded else { throw StepError.failed("Couldn’t turn on Zygisk: \(r.output)") }
            needsReboot = true
        }

        var states = await MagiskModules.deviceStates(adb)
        _ = await adb.shell("mkdir -p \(Self.remoteDir)")

        for (index, var module) in modules.enumerated() {
            try Task.checkCancellation()
            ctx.progress(Double(index) / Double(modules.count))
            let name = module.zip.lastPathComponent

            if let id = module.id, let state = states[id] {
                switch state {
                case .active: ctx.log("\(name): already active"); continue
                case .pendingReboot: ctx.log("\(name): installed, waiting for reboot"); needsReboot = true; continue
                case .disabled:
                    ctx.log("\(name): re-enabling")
                    _ = await adb.su("rm -f \(MagiskModules.modulesDir)/\(id)/disable \(MagiskModules.modulesDir)/\(id)/remove")
                    needsReboot = true
                    continue
                case .notInstalled: break
                }
            }

            let remote = "\(Self.remoteDir)/module-\(index).zip"
            ctx.log("$ adb push \(name)")
            let push = await adb.run(["push", module.zip.path, remote], timeout: 300)
            guard push.succeeded else { throw StepError.failed("Couldn’t copy \(name) to the emulator: \(push.output)") }

            if module.id == nil {
                // macOS can't open this zip (e.g. XZ-compressed), so read module.prop with Magisk's busybox.
                let prop = await adb.su("/data/adb/magisk/busybox unzip -p \(remote) module.prop", timeout: 30)
                guard let id = MagiskModules.parseProp(prop.output)["id"] else {
                    throw StepError.failed("\(name) has no readable module.prop.")
                }
                module.id = id
                cache.store(id, for: module.zip)
                states = await MagiskModules.deviceStates(adb)
                if states[id] == .active { ctx.log("\(name): already active"); _ = await adb.shell("rm -f \(remote)"); continue }
            }

            ctx.log("$ magisk --install-module \(name)")
            let install = await adb.su("magisk --install-module \(remote)", timeout: 300)
            install.output.split(whereSeparator: \.isNewline).forEach { ctx.log(String($0)) }
            _ = await adb.shell("rm -f \(remote)")
            guard install.succeeded else { throw StepError.failed("Magisk couldn’t install \(name).") }
            needsReboot = true
        }
        ctx.progress(1)

        if needsReboot {
            try await adb.rebootAndWait(log: ctx.log)
            ctx.progress(nil)
        }

        // Log what each module reports about itself after boot (Shamiko and PIF update their description).
        let after = await MagiskModules.deviceStates(adb)
        for module in modules {
            guard let id = module.id ?? cache.id(for: module.zip) else { continue }
            let prop = MagiskModules.parseProp(await adb.su("cat \(MagiskModules.modulesDir)/\(id)/module.prop", timeout: 10).output)
            ctx.log("\(prop["name"] ?? id) \(prop["version"] ?? ""): \(after[id].map { "\($0)" } ?? "missing") — \(prop["description"] ?? "")")
        }
    }
}

struct VerifyStep: PipelineStep {
    let id = "verify", title = "Verify", subtitle = "Everything is installed and working", symbol = "checkmark.shield.fill"
    let group = StepGroup.emulator

    func check(_ ctx: StepContext) async -> CheckResult {
        if ctx.variant == .stock {
            guard let adb = await device(ctx), await adb.isBooted() else { return .missing("Runs once the emulator is up.") }
            guard case .satisfied = await InstallAPKsStep().check(ctx) else { return .missing("Some apps aren’t installed.") }
            return await adb.hasRoot() ? .missing("Stock emulator unexpectedly has root.") : .satisfied("Stock · not rooted")
        }
        guard let adb = await device(ctx), await adb.hasRoot() else { return .missing("Runs once the emulator has root.") }
        let version = await adb.su("magisk -v", timeout: 10).output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard case .satisfied = await InstallAPKsStep().check(ctx) else { return .missing("Some apps aren’t installed.") }
        guard case .satisfied = await InstallModulesStep().check(ctx) else { return .missing("Some modules aren’t active.") }
        return .satisfied("Rooted · Magisk \(version.split(separator: ":").first.map(String.init) ?? version)")
    }

    func perform(_ ctx: StepContext) async throws {
        throw StepError.failed("Verification failed. Check the steps above for what’s missing.")
    }
}
