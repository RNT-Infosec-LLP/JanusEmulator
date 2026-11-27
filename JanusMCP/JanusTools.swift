import Foundation

/// Result of a tool call: MCP content blocks plus the error flag.
struct ToolOutput {
    var content: [[String: Any]] = []
    var isError = false

    static func text(_ s: String) -> ToolOutput { ToolOutput(content: [["type": "text", "text": s]]) }
    static func error(_ s: String) -> ToolOutput { ToolOutput(content: [["type": "text", "text": s]], isError: true) }
    static func json(_ object: Any) -> ToolOutput {
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])) ?? Data()
        return .text(String(decoding: data, as: UTF8.self))
    }

    var json: [String: Any] { ["content": content, "isError": isError] }
}

/// The emulator tools exposed over MCP.
struct JanusTools: Sendable {
    let paths: Paths

    private func controller(_ avd: String) -> EmulatorController { EmulatorController(paths: paths, avdName: avd) }

    /// The Janus emulator that is currently up (rooted preferred), if any.
    private func running() async -> EmulatorController? {
        for avd in JanusConfig.candidateAVDs {
            let c = controller(avd)
            if await c.device() != nil { return c }
        }
        return nil
    }

    // MARK: Definitions

    nonisolated(unsafe) static let definitions: [[String: Any]] = [
        tool("emulator_status", "Emulator status",
             "Reports each Janus emulator (rooted and stock): stopped, booting or running, adb serial, Android version, whether Magisk root is available, and the traffic proxy.",
             [:], readOnly: true),
        tool("emulator_start", "Start emulator",
             "Starts a Janus emulator (cold boot) and by default waits until Android has booted. variant=rooted uses the Magisk-patched ramdisk; variant=stock is plain Android without root. Traffic goes through the proxy if one is set.",
             ["variant": ["type": "string", "enum": ["rooted", "stock"], "description": "Which emulator. Default rooted."],
              "headless": prop("boolean", "Run without a window. Default false."),
              "wait": prop("boolean", "Wait for boot to finish (up to 5 minutes). Default true.")]),
        tool("emulator_stop", "Stop emulator", "Cleanly shuts down the running Janus emulator.", [:], destructive: true),
        tool("proxy_get", "Get traffic proxy", "Shows the traffic proxy settings and whether the running emulator is using them.",
             [:], readOnly: true),
        tool("proxy_set", "Set traffic proxy",
             "Routes all emulator traffic through an HTTP proxy such as Burp Suite or mitmproxy (or turns it off). Applies to the running emulator's Android proxy at once; apps that ignore the system proxy are captured after the next emulator start.",
             ["enabled": prop("boolean", "Turn the proxy on or off."),
              "host": prop("string", "Proxy host as seen from this Mac. Default 127.0.0.1."),
              "port": prop("integer", "Proxy port. Default 8080."),
              "block_quic": prop("boolean", "Rooted only: block UDP 443 so HTTP/3 falls back to TCP. Default true.")],
             required: ["enabled"]),
        tool("proxy_install_ca", "Install proxy CA",
             "Installs a proxy CA certificate (PEM or DER, e.g. Burp cacert.der) on the running emulator. Rooted: becomes a trusted system CA after a reboot. Stock: copied to /sdcard/Download for manual install.",
             ["path": prop("string", "Absolute path to the certificate on this Mac.")], required: ["path"]),
        tool("adb_shell", "Run shell command",
             "Runs a command in the Android shell. With root=true it runs as root through Magisk su. Returns exit code and output.",
             ["command": prop("string", "Shell command to run on the device."),
              "root": prop("boolean", "Run as root via `su -c`. Default false."),
              "timeout_seconds": prop("integer", "Kill the command after this many seconds. Default 60, max 600.")],
             required: ["command"], destructive: true),
        tool("install_apk", "Install APK",
             "Installs an APK file from this Mac onto the emulator (replaces an existing install and grants runtime permissions).",
             ["path": prop("string", "Absolute path to the .apk on this Mac.")], required: ["path"]),
        tool("list_packages", "List packages", "Lists installed Android package names.",
             ["filter": prop("string", "Only return packages containing this text."),
              "third_party_only": prop("boolean", "Only user-installed apps. Default false.")], readOnly: true),
        tool("launch_app", "Launch app", "Starts an app's launcher activity by package name.",
             ["package": prop("string", "Package name, e.g. com.android.settings.")], required: ["package"]),
        tool("screenshot", "Screenshot", "Returns a PNG screenshot of the emulator screen.", [:], readOnly: true),
        tool("ui_dump", "Dump UI hierarchy",
             "Returns the current screen's view hierarchy as XML (uiautomator), with text, resource IDs and bounds for tapping.",
             [:], readOnly: true),
        tool("ui_input", "Send input",
             "Sends touch or keyboard input. action=tap (x,y), swipe (x,y,x2,y2,duration_ms), text (text), key (key: e.g. HOME, BACK, ENTER, APP_SWITCH or a keycode number).",
             ["action": ["type": "string", "enum": ["tap", "swipe", "text", "key"], "description": "Input type."],
              "x": prop("integer", "X in screen pixels."), "y": prop("integer", "Y in screen pixels."),
              "x2": prop("integer", "Swipe end X."), "y2": prop("integer", "Swipe end Y."),
              "duration_ms": prop("integer", "Swipe duration. Default 300."),
              "text": prop("string", "Text to type (action=text)."),
              "key": prop("string", "Key name or keycode (action=key).")],
             required: ["action"]),
        tool("logcat", "Read logcat", "Returns recent logcat lines.",
             ["lines": prop("integer", "Number of recent lines. Default 200, max 5000."),
              "filter": prop("string", "Only lines containing this text (case-insensitive)."),
              "package": prop("string", "Only lines from this app's process.")], readOnly: true),
        tool("push_file", "Push file", "Copies a file from this Mac to the device.",
             ["local_path": prop("string", "Absolute path on this Mac."),
              "remote_path": prop("string", "Destination path on the device, e.g. /sdcard/Download/x.")],
             required: ["local_path", "remote_path"]),
        tool("pull_file", "Pull file", "Copies a file from the device to this Mac.",
             ["remote_path": prop("string", "Path on the device."),
              "local_path": prop("string", "Absolute destination path on this Mac.")],
             required: ["remote_path", "local_path"]),
        tool("magisk_modules", "Magisk modules",
             "Lists installed Magisk modules with their state (active, pending reboot, disabled) and description, plus whether Zygisk is on.",
             [:], readOnly: true),
    ]

    private static func tool(_ name: String, _ title: String, _ description: String, _ properties: [String: Any],
                             required: [String] = [], readOnly: Bool = false, destructive: Bool = false) -> [String: Any] {
        var schema: [String: Any] = ["type": "object", "properties": properties]
        if !required.isEmpty { schema["required"] = required }
        return ["name": name, "title": title, "description": description, "inputSchema": schema,
                "annotations": ["title": title, "readOnlyHint": readOnly, "destructiveHint": destructive,
                                "openWorldHint": false]]
    }

    private static func prop(_ type: String, _ description: String) -> [String: Any] {
        ["type": type, "description": description]
    }

    // MARK: Dispatch

    func call(_ name: String, _ args: [String: Any]) async -> ToolOutput {
        do {
            switch name {
            case "emulator_status": return await status()
            case "emulator_start": return try await start(args)
            case "emulator_stop":
                guard let c = await running() else { return .text("No Janus emulator is running.") }
                await c.stop(); return .text("Emulator \(c.avdName) stopped.")
            case "proxy_get": return await proxyGet()
            case "proxy_set": return try await proxySet(args)
            case "proxy_install_ca": return try await proxyInstallCA(args)
            case "adb_shell": return try await shell(args)
            case "install_apk": return try await installAPK(args)
            case "list_packages": return try await listPackages(args)
            case "launch_app": return try await launchApp(args)
            case "screenshot": return try await screenshot()
            case "ui_dump": return try await uiDump()
            case "ui_input": return try await input(args)
            case "logcat": return try await logcat(args)
            case "push_file": return try await push(args)
            case "pull_file": return try await pull(args)
            case "magisk_modules": return try await modules()
            default: return .error("Unknown tool \(name)")
            }
        } catch {
            return .error(error.localizedDescription)
        }
    }

    // MARK: Tools

    private func device() async throws -> ADB {
        guard let adb = await running()?.device() else {
            throw StepError.failed("No Janus emulator is running. Call emulator_start first.")
        }
        return adb
    }

    private func status() async -> ToolOutput {
        var emulators: [[String: Any]] = []
        for avd in JanusConfig.candidateAVDs {
            let s = await controller(avd).status()
            var e: [String: Any] = ["avd": avd, "state": s.state.rawValue, "rooted": s.rooted,
                                    "exists": FileManager.default.fileExists(atPath: paths.avdConfig(avd).path)]
            if let v = EmulatorVariant(avdName: avd) { e["variant"] = v.rawValue }
            if let v = s.serial { e["serial"] = v }
            if let v = s.androidVersion { e["android_version"] = v }
            if let v = s.magiskVersion { e["magisk_version"] = v }
            emulators.append(e)
        }
        let proxy = TrafficProxy.load(paths)
        return .json(["emulators": emulators,
                      "proxy": proxy.enabled ? proxy.hostPort : "off"])
    }

    private func start(_ args: [String: Any]) async throws -> ToolOutput {
        let variant = args.string("variant").flatMap(EmulatorVariant.init(rawValue:)) ?? .rooted
        let avd = JanusConfig.avdOverride ?? variant.avdName
        guard FileManager.default.fileExists(atPath: paths.avdConfig(avd).path) else {
            return .error("\(avd) doesn’t exist yet. Open Janus Emulator, pick \(variant.label), and run Set Up.")
        }
        if let other = await running(), other.avdName != avd {
            return .error("\(other.avdName) is already running. Stop it first with emulator_stop.")
        }
        let c = controller(avd)
        try await c.start(headless: args.bool("headless") ?? false)
        guard args.bool("wait") ?? true else { return .text("\(avd) starting. Poll emulator_status until state is running.") }
        let adb = try await c.waitUntilBooted()
        let proxyLog = await c.applyProxy(to: adb)
        return .text("\(avd) booted (\(adb.serial)). Root: \(await adb.hasRoot() ? "yes" : "no").\n" + proxyLog.joined(separator: "\n"))
    }

    private func proxyGet() async -> ToolOutput {
        let s = TrafficProxy.load(paths)
        var out: [String: Any] = ["enabled": s.enabled, "host": s.host, "port": s.port, "block_quic": s.blockQUIC,
                                  "device_address": s.deviceHostPort]
        if let c = await running() {
            out["running_avd"] = c.avdName
            out["emulator_level_active"] = await TrafficProxy.emulatorLevelActive(s, avdName: c.avdName)
            if let adb = await c.device() {
                out["android_http_proxy"] = await adb.shell("settings get global http_proxy", timeout: 10).output
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return .json(out)
    }

    private func proxySet(_ args: [String: Any]) async throws -> ToolOutput {
        var s = TrafficProxy.load(paths)
        guard let enabled = args.bool("enabled") else { return .error("enabled is required") }
        s.enabled = enabled
        if let host = args.string("host") { s.host = host.trimmingCharacters(in: .whitespaces) }
        if let port = args.int("port") { s.port = port }
        if let q = args.bool("block_quic") { s.blockQUIC = q }
        guard !s.enabled || s.isValid else { return .error("Invalid host or port.") }
        try TrafficProxy.save(s, paths)

        var lines = [s.enabled ? "Proxy set to \(s.hostPort)." : "Proxy turned off."]
        if let c = await running(), let adb = await c.device() {
            lines += await TrafficProxy.applyLive(s, adb: adb)
            let active = await TrafficProxy.emulatorLevelActive(s, avdName: c.avdName)
            if s.enabled && !active {
                lines.append("Restart the emulator (emulator_stop, then emulator_start) to also capture apps that ignore the system proxy.")
            }
        } else {
            lines.append("Takes effect on the next emulator_start.")
        }
        return .text(lines.joined(separator: "\n"))
    }

    private func proxyInstallCA(_ args: [String: Any]) async throws -> ToolOutput {
        guard let path = args.string("path"), FileManager.default.fileExists(atPath: path) else {
            return .error("Certificate not found at \(args.string("path") ?? "nil")")
        }
        let result = try await TrafficProxy.installCA(URL(filePath: path), adb: try await device())
        return .text(result.message)
    }

    private func shell(_ args: [String: Any]) async throws -> ToolOutput {
        guard let command = args.string("command"), !command.isEmpty else { return .error("command is required") }
        let timeout = TimeInterval(min(600, max(1, args.int("timeout_seconds") ?? 60)))
        let adb = try await device()
        let r = args.bool("root") == true ? await adb.su(command, timeout: timeout) : await adb.shell(command, timeout: timeout)
        var text = r.output.isEmpty ? "(no output)" : r.output
        if text.count > 100_000 { text = String(text.prefix(100_000)) + "\n…(truncated)" }
        let header = r.timedOut ? "Timed out after \(Int(timeout)) s" : "Exit code \(r.exitCode)"
        return ToolOutput(content: [["type": "text", "text": "\(header)\n\(text)"]], isError: !r.succeeded)
    }

    private func installAPK(_ args: [String: Any]) async throws -> ToolOutput {
        guard let path = args.string("path"), FileManager.default.fileExists(atPath: path) else {
            return .error("APK not found at \(args.string("path") ?? "nil")")
        }
        let adb = try await device()
        let r = await adb.run(["install", "-r", "-g", path], timeout: 300)
        let pkg = try? await APKManifest.packageName(of: URL(filePath: path))
        return r.output.contains("Success")
            ? .text("Installed \(pkg ?? URL(filePath: path).lastPathComponent).")
            : .error("Install failed: \(r.output)")
    }

    private func listPackages(_ args: [String: Any]) async throws -> ToolOutput {
        let adb = try await device()
        let flag = args.bool("third_party_only") == true ? " -3" : ""
        let out = await adb.shell("pm list packages\(flag)", timeout: 30).output
        var names = out.split(whereSeparator: \.isNewline).compactMap { line -> String? in
            line.hasPrefix("package:") ? String(line.dropFirst(8)) : nil
        }.sorted()
        if let filter = args.string("filter")?.lowercased(), !filter.isEmpty {
            names = names.filter { $0.lowercased().contains(filter) }
        }
        return .text(names.isEmpty ? "(none)" : names.joined(separator: "\n"))
    }

    private func launchApp(_ args: [String: Any]) async throws -> ToolOutput {
        guard let pkg = args.string("package"), pkg.range(of: #"^[A-Za-z0-9_.]+$"#, options: .regularExpression) != nil else {
            return .error("package must be a valid package name")
        }
        let adb = try await device()
        let r = await adb.shell("monkey -p \(pkg) -c android.intent.category.LAUNCHER 1", timeout: 30)
        return r.output.contains("Events injected") ? .text("Launched \(pkg).") : .error(r.output)
    }

    private func screenshot() async throws -> ToolOutput {
        let adb = try await device()
        let tmp = FileManager.default.temporaryDirectory.appending(path: "janus-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let remote = "/data/local/tmp/janus-screen.png"
        _ = await adb.shell("screencap -p \(remote)", timeout: 30)
        let pull = await adb.run(["pull", remote, tmp.path], timeout: 30)
        _ = await adb.shell("rm -f \(remote)")
        guard pull.succeeded, let data = try? Data(contentsOf: tmp) else { return .error("Screenshot failed: \(pull.output)") }
        return ToolOutput(content: [["type": "image", "data": data.base64EncodedString(), "mimeType": "image/png"]])
    }

    private func uiDump() async throws -> ToolOutput {
        let adb = try await device()
        let remote = "/data/local/tmp/janus-ui.xml"
        _ = await adb.shell("uiautomator dump \(remote)", timeout: 30)
        let r = await adb.shell("cat \(remote); rm -f \(remote)", timeout: 30)
        return r.output.contains("<hierarchy") ? .text(r.output) : .error("UI dump failed: \(r.output)")
    }

    private func input(_ args: [String: Any]) async throws -> ToolOutput {
        let adb = try await device()
        let command: String
        switch args.string("action") {
        case "tap":
            guard let x = args.int("x"), let y = args.int("y") else { return .error("tap needs x and y") }
            command = "input tap \(x) \(y)"
        case "swipe":
            guard let x = args.int("x"), let y = args.int("y"), let x2 = args.int("x2"), let y2 = args.int("y2") else {
                return .error("swipe needs x, y, x2, y2")
            }
            command = "input swipe \(x) \(y) \(x2) \(y2) \(args.int("duration_ms") ?? 300)"
        case "text":
            guard let text = args.string("text") else { return .error("text is required") }
            // `input text` treats spaces specially; %s is its escape for a space.
            command = "input text \(text.replacingOccurrences(of: " ", with: "%s").shellQuoted)"
        case "key":
            guard var key = args.string("key")?.uppercased(), key.range(of: #"^[A-Z0-9_]+$"#, options: .regularExpression) != nil else {
                return .error("key must be a key name like HOME or a keycode number")
            }
            if Int(key) == nil, !key.hasPrefix("KEYCODE_") { key = "KEYCODE_" + key }
            command = "input keyevent \(key)"
        default:
            return .error("action must be tap, swipe, text or key")
        }
        let r = await adb.shell(command, timeout: 30)
        return r.succeeded ? .text("OK: \(command)") : .error(r.output)
    }

    private func logcat(_ args: [String: Any]) async throws -> ToolOutput {
        let adb = try await device()
        let lines = min(5000, max(1, args.int("lines") ?? 200))
        var command = "logcat -d -t \(lines)"
        if let pkg = args.string("package"), pkg.range(of: #"^[A-Za-z0-9_.]+$"#, options: .regularExpression) != nil {
            let pid = await adb.shell("pidof \(pkg)", timeout: 10).output.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !pid.isEmpty else { return .error("\(pkg) isn’t running.") }
            command += " --pid=\(pid.split(separator: " ")[0])"
        }
        var out = await adb.shell(command, timeout: 60).output
        if let filter = args.string("filter")?.lowercased(), !filter.isEmpty {
            out = out.split(whereSeparator: \.isNewline).filter { $0.lowercased().contains(filter) }.joined(separator: "\n")
        }
        return .text(out.isEmpty ? "(no lines)" : out)
    }

    private func push(_ args: [String: Any]) async throws -> ToolOutput {
        guard let local = args.string("local_path"), let remote = args.string("remote_path") else {
            return .error("local_path and remote_path are required")
        }
        let adb = try await device()
        let r = await adb.run(["push", local, remote], timeout: 600)
        return r.succeeded ? .text(r.output) : .error(r.output)
    }

    private func pull(_ args: [String: Any]) async throws -> ToolOutput {
        guard let remote = args.string("remote_path"), let local = args.string("local_path") else {
            return .error("remote_path and local_path are required")
        }
        let adb = try await device()
        let r = await adb.run(["pull", remote, local], timeout: 600)
        return r.succeeded ? .text(r.output) : .error(r.output)
    }

    private func modules() async throws -> ToolOutput {
        let adb = try await device()
        guard await adb.hasRoot() else { return .error("Root isn’t available, so modules can’t be read.") }
        let states = MagiskModules.parseDeviceStates(await adb.su(MagiskModules.listCommand, timeout: 20).output)
        var list: [[String: Any]] = []
        for (id, state) in states.sorted(by: { $0.key < $1.key }) {
            let prop = MagiskModules.parseProp(await adb.su("cat \(MagiskModules.modulesDir)/\(id)/module.prop 2>/dev/null || cat \(MagiskModules.updateDir)/\(id)/module.prop", timeout: 10).output)
            list.append(["id": id, "state": "\(state)", "name": prop["name"] ?? id,
                         "version": prop["version"] ?? "", "description": prop["description"] ?? ""])
        }
        return .json(["zygisk": await MagiskModules.zygiskEnabled(adb), "modules": list])
    }
}

private extension Dictionary where Key == String, Value == Any {
    func string(_ k: String) -> String? { self[k] as? String }
    func bool(_ k: String) -> Bool? { self[k] as? Bool }
    func int(_ k: String) -> Int? {
        if let i = self[k] as? Int { return i }
        if let d = self[k] as? Double { return Int(d) }
        if let s = self[k] as? String { return Int(s) }
        return nil
    }
}
