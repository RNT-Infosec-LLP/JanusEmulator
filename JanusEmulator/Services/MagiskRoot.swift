import Foundation
import CryptoKit

// MARK: - Downloads

enum Downloader {
    /// Downloads `url` to `destination`, verifies its SHA-256 and moves it into place atomically.
    static func download(_ url: URL, to destination: URL, sha256 expected: String,
                         log: @Sendable (String) -> Void) async throws {
        log("$ curl -L \(url.absoluteString)")
        let (temp, response) = try await URLSession.shared.download(from: url)
        defer { try? FileManager.default.removeItem(at: temp) }
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw StepError.failed("Download failed: HTTP \(http.statusCode) from \(url.host() ?? "server").")
        }
        let actual = try sha256(of: temp)
        guard actual == expected.lowercased() else {
            throw StepError.failed("Checksum mismatch for \(url.lastPathComponent). Expected \(expected), got \(actual).")
        }
        log("SHA-256 OK: \(actual)")
        let fm = FileManager.default
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? fm.removeItem(at: destination)
        try fm.moveItem(at: temp, to: destination)
    }

    static func sha256(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - AVD creation

enum AVDCreator {
    /// `avdmanager create avd`, then pins the hardware settings from JanusConfig (SDD §6 step 12).
    static func create(name: String, paths: Paths, log: @Sendable (String) -> Void) async throws {
        guard paths.javaHome != nil else { throw StepError.failed("Java 17 is needed to create the emulator.") }
        let args = ["create", "avd", "-n", name, "-k", JanusConfig.systemImagePackage,
                    "-d", JanusConfig.deviceProfile, "--force"]
        log("$ avdmanager \(args.joined(separator: " "))")
        // "no" answers the "create a custom hardware profile?" prompt.
        let result = await ProcessRunner.run(paths.avdmanager, args, environment: paths.environment,
                                             stdin: "no\n", timeout: 180)
        result.output.split(whereSeparator: \.isNewline).suffix(4).forEach { log(String($0)) }
        let config = paths.avdConfig(name)
        guard result.succeeded, FileManager.default.fileExists(atPath: config.path) else {
            throw StepError.failed("avdmanager couldn’t create \(name).")
        }
        let text = try String(contentsOf: config, encoding: .utf8)
        try updatingINI(text, with: settings).write(to: config, atomically: true, encoding: .utf8)
        log("Configured \(name): \(JanusConfig.ramMB) MB RAM, \(JanusConfig.cpuCores) cores, \(JanusConfig.dataPartition) data")
    }

    static var settings: [(String, String)] {
        [("hw.ramSize", "\(JanusConfig.ramMB)"),
         ("hw.cpu.ncore", "\(JanusConfig.cpuCores)"),
         ("disk.dataPartition.size", JanusConfig.dataPartition),
         ("PlayStore.enabled", "yes"),
         ("hw.keyboard", "yes"),
         ("hw.gpu.enabled", "yes"),
         ("hw.gpu.mode", "auto")]
    }

    /// Replaces `key=value` lines in an AVD config.ini, appending keys that aren't there.
    static func updatingINI(_ text: String, with settings: [(String, String)]) -> String {
        var lines = text.components(separatedBy: "\n")
        if lines.last == "" { lines.removeLast() }
        for (key, value) in settings {
            if let i = lines.firstIndex(where: { $0.split(separator: "=", maxSplits: 1).first?
                .trimmingCharacters(in: .whitespaces) == key }) {
                lines[i] = "\(key)=\(value)"
            } else {
                lines.append("\(key)=\(value)")
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }
}

// MARK: - Ramdisk patching

/// Patches the emulator's stock ramdisk with Magisk, the same way Magisk's own boot_patch.sh does,
/// by running magiskboot on the (stock-booted) emulator. Root isn't needed for this (SDD §6.1).
enum MagiskPatcher {
    static let remoteDir = "/data/local/tmp/janus"

    /// Files taken from the Magisk APK: (path in APK, name on device).
    static let binaries = [
        ("lib/arm64-v8a/libmagiskboot.so", "magiskboot"),
        ("lib/arm64-v8a/libmagiskinit.so", "magiskinit"),
        ("lib/arm64-v8a/libmagisk.so", "magisk"),
        ("lib/arm64-v8a/libinit-ld.so", "init-ld"),
    ]

    /// Exit codes of the device script.
    enum Code: Int32 { case ok = 0, alreadyPatched = 3, unsupported = 4 }

    /// Candidate stock ramdisks: a `.orig` backup (left by manual rooting) first, then ramdisk.img.
    static func stockCandidates(_ paths: Paths) -> [URL] {
        [paths.systemImage.appending(path: "ramdisk.img.orig"), paths.systemImage.appending(path: "ramdisk.img")]
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    static func patch(adb: ADB, paths: Paths, log: @Sendable (String) -> Void) async throws {
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appending(path: "janus-magisk-\(UUID().uuidString)")
        try fm.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: work) }

        // 1. Pull the binaries out of the Magisk APK on the Mac.
        for (entry, name) in binaries {
            let out = await ProcessRunner.run(URL(filePath: "/usr/bin/unzip"),
                                              ["-o", "-j", paths.magiskAPK.path, entry, "-d", work.path], timeout: 30)
            let extracted = work.appending(path: (entry as NSString).lastPathComponent)
            guard out.succeeded, fm.fileExists(atPath: extracted.path) else {
                throw StepError.failed("\(entry) is missing from \(JanusConfig.magiskFileName).")
            }
            try fm.moveItem(at: extracted, to: work.appending(path: name))
        }
        try script.write(to: work.appending(path: "patch.sh"), atomically: true, encoding: .utf8)

        // 2. Push them to the device.
        _ = await adb.shell("rm -rf \(remoteDir) && mkdir -p \(remoteDir)", timeout: 20)
        for name in binaries.map(\.1) + ["patch.sh"] {
            let push = await adb.run(["push", work.appending(path: name).path, "\(remoteDir)/\(name)"], timeout: 120)
            guard push.succeeded else { throw StepError.failed("adb push \(name) failed: \(push.output.lastLine)") }
        }
        defer { Task { _ = await adb.shell("rm -rf \(remoteDir)", timeout: 20) } }

        // 3. Patch the first ramdisk that is really stock.
        let candidates = stockCandidates(paths)
        guard !candidates.isEmpty else { throw StepError.failed("The system image has no ramdisk.img.") }
        for source in candidates {
            log("$ magiskboot: patching \(source.lastPathComponent)")
            let push = await adb.run(["push", source.path, "\(remoteDir)/ramdisk.img"], timeout: 120)
            guard push.succeeded else { throw StepError.failed("adb push ramdisk failed: \(push.output.lastLine)") }

            let run = await adb.shell("sh \(remoteDir)/patch.sh", timeout: 180)
            run.output.split(whereSeparator: \.isNewline).forEach { log(String($0)) }
            switch Code(rawValue: run.exitCode) {
            case .ok:
                try fm.createDirectory(at: paths.avdState, withIntermediateDirectories: true)
                let partial = paths.patchedRamdisk.appendingPathExtension("part")
                try? fm.removeItem(at: partial)
                let pull = await adb.run(["pull", "\(remoteDir)/ramdisk-magisk.img", partial.path], timeout: 120)
                guard pull.succeeded, fm.fileExists(atPath: partial.path) else {
                    throw StepError.failed("adb pull of the patched ramdisk failed: \(pull.output.lastLine)")
                }
                try? fm.removeItem(at: paths.patchedRamdisk)
                try fm.moveItem(at: partial, to: paths.patchedRamdisk)
                log("Saved \(paths.patchedRamdisk.path)")
                return
            case .alreadyPatched:
                log("\(source.lastPathComponent) is already patched by Magisk; trying the next one.")
                continue
            case .unsupported:
                throw StepError.failed("\(source.lastPathComponent) was modified by another tool. Reinstall the system image.")
            case nil:
                throw StepError.failed("Patching failed (exit \(run.exitCode)): \(run.output.lastLine)")
            }
        }
        throw StepError.failed("No stock ramdisk found: every ramdisk in the system image is already patched. Reinstall the system image.")
    }

    /// Mirrors the ramdisk part of Magisk v31's boot_patch.sh. The emulator ramdisk is a bare
    /// compressed cpio, not a boot.img, so we decompress, patch the cpio and recompress in the same format.
    static let script = #"""
    cd /data/local/tmp/janus || exit 1
    chmod 755 magiskboot magiskinit magisk init-ld
    # Read by magiskboot's "cpio patch" command.
    export KEEPVERITY=true KEEPFORCEENCRYPT=true
    rm -f ramdisk.cpio ramdisk-magisk.img config *.xz ramdisk.cpio.orig janus.rc

    # Prints "Detected format: lz4_legacy" (older magiskboot: "Detected format: [lz4_legacy]").
    FMT=$(./magiskboot decompress ramdisk.img ramdisk.cpio 2>&1 | sed -n 's/.*Detected format:[[:space:]]*\[\{0,1\}\([A-Za-z0-9_]*\).*/\1/p')
    if [ ! -f ramdisk.cpio ]; then cp ramdisk.img ramdisk.cpio; FMT=raw; fi
    echo "- Ramdisk format: ${FMT:-raw}"

    ./magiskboot cpio ramdisk.cpio test
    case $? in
      0) echo "- Stock ramdisk detected" ;;
      1) echo "! Ramdisk is already patched by Magisk"; exit 3 ;;
      *) echo "! Ramdisk was patched by an unsupported program"; exit 4 ;;
    esac

    SHA1=$(./magiskboot sha1 ramdisk.img 2>/dev/null)
    cp -af ramdisk.cpio ramdisk.cpio.orig
    ./magiskboot compress=xz magisk magisk.xz || exit 1
    ./magiskboot compress=xz init-ld init-ld.xz || exit 1

    echo "KEEPVERITY=true" > config
    echo "KEEPFORCEENCRYPT=true" >> config
    echo "RECOVERYMODE=false" >> config
    echo "VENDORBOOT=false" >> config
    [ -n "$SHA1" ] && echo "SHA1=$SHA1" >> config

    # Grant root to adb shell (uid 2000) on every boot, so setup needs no tap on Magisk's prompt
    # and a prompt that timed out (which Magisk stores as "deny") can't lock the shell out.
    # Magisk injects overlay.d/*.rc into init and replaces ${MAGISKTMP} with its tmpfs path.
    cat > janus.rc <<'RC'
    on property:sys.boot_completed=1
        exec_background u:r:magisk:s0 0 0 -- ${MAGISKTMP}/magisk --sqlite "REPLACE INTO policies (uid,policy,until,logging,notification) VALUES(2000,2,0,1,0)"
    RC

    echo "- Patching ramdisk"
    ./magiskboot cpio ramdisk.cpio \
      "add 0750 init magiskinit" \
      "mkdir 0750 overlay.d" \
      "mkdir 0750 overlay.d/sbin" \
      "add 0644 overlay.d/sbin/magisk.xz magisk.xz" \
      "add 0644 overlay.d/sbin/init-ld.xz init-ld.xz" \
      "add 0644 overlay.d/janus.rc janus.rc" \
      "patch" \
      "backup ramdisk.cpio.orig" \
      "mkdir 000 .backup" \
      "add 000 .backup/.magisk config" || { echo "! Unable to patch ramdisk"; exit 1; }

    if [ -z "$FMT" ] || [ "$FMT" = raw ]; then
      cp ramdisk.cpio ramdisk-magisk.img
    else
      ./magiskboot compress="$FMT" ramdisk.cpio ramdisk-magisk.img || exit 1
    fi
    ./magiskboot cpio ramdisk.cpio test
    [ $? -eq 1 ] || { echo "! Patched ramdisk didn't verify"; exit 1; }
    echo "- Done"
    exit 0
    """#
}

extension String {
    /// Last non-empty line, for short error messages.
    var lastLine: String {
        split(whereSeparator: \.isNewline).last.map { String($0).trimmingCharacters(in: .whitespaces) } ?? "no output"
    }
}
