import Foundation

/// A bundled Magisk module zip and what we know about it.
struct ModuleInfo: Sendable, Equatable {
    let zip: URL
    /// From module.prop. nil when macOS can't read the zip (e.g. Shamiko uses XZ compression)
    /// and the ID hasn't been learned from the device yet.
    var id: String?
    /// True when the zip ships Zygisk libraries (`zygisk/*.so`), which only load with Zygisk on.
    let needsZygisk: Bool
}

/// State of one module on the device, from `/data/adb/modules/<id>`.
enum ModuleDeviceState: Equatable, Sendable {
    case notInstalled
    case pendingReboot   // installed into modules_update, or has an `update` flag
    case disabled        // `disable` or `remove` flag present
    case active
}

enum MagiskModules {
    // MARK: Reading the bundled zips (on the Mac)

    static func info(for zip: URL, cache: ModuleIDCache) async -> ModuleInfo {
        let listing = await ProcessRunner.run(URL(filePath: "/usr/bin/unzip"), ["-Z1", zip.path], timeout: 30)
        let needsZygisk = listing.output.split(whereSeparator: \.isNewline)
            .contains { $0.hasPrefix("zygisk/") && $0.hasSuffix(".so") }

        var id = cache.id(for: zip)
        if id == nil {
            let prop = await ProcessRunner.run(URL(filePath: "/usr/bin/unzip"), ["-p", zip.path, "module.prop"], timeout: 30)
            if prop.succeeded, let parsed = parseProp(prop.output)["id"] {
                id = parsed
                cache.store(parsed, for: zip)
            }
        }
        return ModuleInfo(zip: zip, id: id, needsZygisk: needsZygisk)
    }

    /// Parses `key=value` lines (module.prop). Tolerates CRLF and a UTF-8 BOM.
    static func parseProp(_ text: String) -> [String: String] {
        var out: [String: String] = [:]
        for raw in text.replacingOccurrences(of: "\u{FEFF}", with: "").split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.hasPrefix("#"), let eq = line.firstIndex(of: "=") else { continue }
            out[String(line[..<eq])] = String(line[line.index(after: eq)...])
        }
        return out
    }

    // MARK: Device state

    static let modulesDir = "/data/adb/modules"
    static let updateDir = "/data/adb/modules_update"

    /// One root command that prints `<id>:<comma-separated files>` for every installed and pending module.
    static let listCommand = """
    for base in \(modulesDir) \(updateDir); do [ -d $base ] || continue; \
    for m in $base/*; do [ -d $m ] || continue; echo "$base|${m##*/}:$(ls -A $m | tr '\\n' ',')"; done; done
    """

    static func deviceStates(_ adb: ADB) async -> [String: ModuleDeviceState] {
        let out = await adb.su(listCommand, timeout: 20).output
        return parseDeviceStates(out)
    }

    static func parseDeviceStates(_ output: String) -> [String: ModuleDeviceState] {
        var states: [String: ModuleDeviceState] = [:]
        for line in output.split(whereSeparator: \.isNewline) {
            guard let bar = line.firstIndex(of: "|"), let colon = line.firstIndex(of: ":") else { continue }
            let base = line[..<bar]
            let id = String(line[line.index(after: bar)..<colon])
            let files = Set(line[line.index(after: colon)...].split(separator: ",").map(String.init))
            let state: ModuleDeviceState
            if base == updateDir || files.contains("update") {
                state = .pendingReboot
            } else if files.contains("disable") || files.contains("remove") {
                state = .disabled
            } else if files.contains("module.prop") {
                state = .active
            } else {
                state = .notInstalled
            }
            // A module in modules/ with an update waiting is still "pending"; never downgrade pending to active.
            if states[id] == .pendingReboot { continue }
            states[id] = state
        }
        return states
    }

    static func zygiskEnabled(_ adb: ADB) async -> Bool {
        let out = await adb.su("magisk --sqlite \"SELECT value FROM settings WHERE key='zygisk'\"", timeout: 15).output
        return out.contains("value=1")
    }
}

/// Remembers module IDs that had to be read on the device, keyed by zip name + size.
final class ModuleIDCache: @unchecked Sendable {
    private let url: URL
    private let lock = NSLock()
    private var map: [String: String]

    init(appSupport: URL) {
        url = appSupport.appending(path: "module-ids.json")
        map = (try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))) ?? [:]
    }

    private func key(_ zip: URL) -> String {
        let size = (try? zip.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return "\(zip.lastPathComponent)#\(size)"
    }

    func id(for zip: URL) -> String? {
        lock.withLock { map[key(zip)] }
    }

    func store(_ id: String, for zip: URL) {
        lock.withLock {
            map[key(zip)] = id
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? JSONEncoder().encode(map).write(to: url, options: .atomic)
        }
    }
}
