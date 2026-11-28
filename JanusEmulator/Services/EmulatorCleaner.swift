import Foundation

/// "Clear cache & files": removes everything Janus created for its emulators, so the next
/// Set Up starts from scratch. Never touches the shared Android SDK, the system image, or AVDs
/// that Janus didn't create (e.g. one made in Android Studio).
enum EmulatorCleaner {
    struct Item: Sendable, Equatable {
        let url: URL
        let label: String
    }

    /// What would be removed, limited to paths that exist.
    static func items(_ paths: Paths) -> [Item] {
        var out: [Item] = []
        for variant in EmulatorVariant.allCases {
            let name = variant.avdName
            out.append(Item(url: paths.avdHome.appending(path: "\(name).avd"), label: "\(variant.label) emulator (\(name))"))
            out.append(Item(url: paths.avdHome.appending(path: "\(name).ini"), label: "\(variant.label) emulator entry"))
        }
        out.append(Item(url: paths.appSupport, label: "Janus data: Magisk download, patched ramdisk, logs, proxy settings"))
        return out.filter { FileManager.default.fileExists(atPath: $0.url.path) }
    }

    /// Bytes on disk (allocated size, so sparse emulator images aren't overstated).
    static func size(of items: [Item]) -> Int64 {
        items.reduce(0) { $0 + allocatedSize($1.url) }
    }

    static func allocatedSize(_ url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .isDirectoryKey]
        guard let values = try? url.resourceValues(forKeys: keys) else { return 0 }
        if values.isDirectory != true { return Int64(values.totalFileAllocatedSize ?? 0) }
        guard let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys)) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in walker {
            total += Int64((try? file.resourceValues(forKeys: keys))?.totalFileAllocatedSize ?? 0)
        }
        return total
    }

    /// Stops any running Janus emulator, then deletes every item. Returns the bytes freed.
    @discardableResult
    static func clear(_ paths: Paths, log: @Sendable (String) -> Void) async throws -> Int64 {
        for variant in EmulatorVariant.allCases {
            let controller = EmulatorController(paths: paths, avdName: variant.avdName)
            guard await controller.processRunning() else { continue }
            log("Stopping \(variant.avdName)…")
            await controller.stop()
            if await controller.processRunning() {
                throw StepError.failed("\(variant.avdName) is still running. Stop it, then try again.")
            }
        }

        return try delete(items(paths), log: log)
    }

    /// Deletes the given items. Separate from `clear` so it can be tested without an emulator.
    @discardableResult
    static func delete(_ items: [Item], log: @Sendable (String) -> Void) throws -> Int64 {
        let freed = size(of: items)
        for item in items {
            log("Removing \(item.url.path)")
            do {
                try FileManager.default.removeItem(at: item.url)
            } catch {
                throw StepError.failed("Couldn’t remove \(item.url.path): \(error.localizedDescription)")
            }
        }
        log(items.isEmpty ? "Nothing to remove." : "Removed \(items.count) items, freed \(formatted(freed)).")
        return freed
    }

    static func formatted(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
