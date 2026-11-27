import Foundation

/// Fixed configuration (SDD §3). There is no settings page, so these are compile-time constants.
enum JanusConfig {
    static let avdName = "Janus_Pixel8_API35"
    static let stockAVDName = "Janus_Pixel8_API35_Stock"

    /// `JANUS_AVD` pins janus-mcp to one AVD (e.g. one made in Android Studio).
    static var avdOverride: String? {
        let env = ProcessInfo.processInfo.environment["JANUS_AVD"]?.trimmingCharacters(in: .whitespaces)
        return env.flatMap { $0.isEmpty ? nil : $0 }
    }
    /// The AVD to start when nothing else is specified.
    static var targetAVD: String { avdOverride ?? avdName }
    /// AVDs janus-mcp looks for when finding the running emulator, in priority order.
    static var candidateAVDs: [String] { avdOverride.map { [$0] } ?? EmulatorVariant.allCases.map(\.avdName) }
    static let deviceProfile = "pixel_8"
    static let apiLevel = 35
    static let androidVersion = "Android 15"
    static let deviceDisplayName = "Pixel 8"
    static let systemImagePackage = "system-images;android-35;google_apis_playstore;arm64-v8a"
    static let systemImageRelativePath = "system-images/android-35/google_apis_playstore/arm64-v8a"
    /// Emulator RAM scaled to the Mac so 8 GB M1/M2 machines stay responsive (M1–M6 support).
    static var ramMB: Int { ramMB(hostBytes: ProcessInfo.processInfo.physicalMemory) }
    static func ramMB(hostBytes: UInt64) -> Int {
        switch hostBytes / 1_073_741_824 {
        case ..<9: 2048      // 8 GB Macs
        case ..<17: 3072     // 16 GB Macs
        default: 4096
        }
    }

    /// Virtual CPU cores: half the Mac's cores, between 2 and 4. Works for every M-series layout.
    static var cpuCores: Int { cpuCores(hostCores: ProcessInfo.processInfo.activeProcessorCount) }
    static func cpuCores(hostCores: Int) -> Int { max(2, min(4, hostCores / 2)) }
    static let dataPartition = "16G"

    static let magiskVersion = "31.1"
    static var magiskFileName: String { "Magisk-v\(magiskVersion).apk" }
    static var magiskURL: URL {
        URL(string: "https://github.com/topjohnwu/Magisk/releases/download/v\(magiskVersion)/\(magiskFileName)")!
    }

    /// SHA-256 of Magisk-v31.1.apk, as published in the GitHub release's asset digest.
    static let magiskSHA256 = "89cefac0a318afa39fb3880c45c87b036c05bc1ebf02a7a715b7f8d7c26ac6e7"

    static let minJavaMajor = 17
    static let minFreeDiskBytes: Int64 = 20 * 1_000_000_000
    static let bootTimeout: TimeInterval = 300

    static let emulatorFlags = ["-no-metrics", "-no-snapshot"]
}

/// Rooted (Magisk) or stock (no root) emulator. Each variant is its own AVD, so both can exist side by side.
enum EmulatorVariant: String, CaseIterable, Identifiable, Sendable, Codable {
    case rooted, stock
    var id: String { rawValue }

    var avdName: String {
        switch self {
        case .rooted: JanusConfig.avdName
        case .stock: JanusConfig.stockAVDName
        }
    }

    var label: String {
        switch self {
        case .rooted: "Rooted"
        case .stock: "Stock"
        }
    }

    var symbol: String {
        switch self {
        case .rooted: "lock.open.fill"
        case .stock: "lock.fill"
        }
    }

    init?(avdName: String) {
        guard let match = Self.allCases.first(where: { $0.avdName == avdName }) else { return nil }
        self = match
    }
}
