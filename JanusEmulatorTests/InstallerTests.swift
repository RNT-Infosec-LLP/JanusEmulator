import XCTest
@testable import Janus_Emulator

final class InstallerTests: XCTestCase {
    private var payload: URL {
        URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Payload")
    }

    // MARK: APK package names (binary manifest parser)

    func testReadsPackageNameFromEveryBundledAPK() async throws {
        let apks = try FileManager.default.contentsOfDirectory(at: payload.appending(path: "APK"), includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "apk" }
        try XCTSkipIf(apks.isEmpty, "Payload/APK is empty (payload binaries aren't in git).")
        for apk in apks {
            let name = try await APKManifest.packageName(of: apk)
            XCTAssertTrue(name.contains("."), "\(apk.lastPathComponent) → \(name)")
            print("\(apk.lastPathComponent) → \(name)")
        }
    }

    func testRejectsNonBinaryXML() {
        XCTAssertThrowsError(try APKManifest.packageName(fromBinaryXML: Data("<manifest/>".utf8)))
    }

    // MARK: Magisk modules

    func testModuleInfoForBundledZips() async throws {
        let cache = ModuleIDCache(appSupport: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
        let zips = try FileManager.default.contentsOfDirectory(at: payload.appending(path: "Modules"), includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "zip" }
        try XCTSkipIf(zips.count < 3, "Payload/Modules doesn't hold the sample modules.")
        var byName: [String: ModuleInfo] = [:]
        for zip in zips { byName[zip.lastPathComponent] = await MagiskModules.info(for: zip, cache: cache) }

        XCTAssertEqual(byName["AlwaysTrustUserCerts_v1.3.zip"]?.id, "trustusercerts")
        XCTAssertEqual(byName["AlwaysTrustUserCerts_v1.3.zip"]?.needsZygisk, false)
        XCTAssertEqual(byName["PlayIntegrityFork-v19.zip"]?.id, "playintegrityfix")
        XCTAssertEqual(byName["PlayIntegrityFork-v19.zip"]?.needsZygisk, true)
        // Shamiko is XZ-compressed: macOS can't read module.prop, so the ID is learned on the device.
        XCTAssertNil(byName["Shamiko-v1.2.5-414-release.zip"]?.id)
        XCTAssertEqual(byName["Shamiko-v1.2.5-414-release.zip"]?.needsZygisk, true)
    }

    func testModuleIDCacheRoundTrip() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let zip = payload.appending(path: "Modules/Shamiko-v1.2.5-414-release.zip")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: zip.path), "Sample module not present.")
        ModuleIDCache(appSupport: dir).store("zygisk_shamiko", for: zip)
        XCTAssertEqual(ModuleIDCache(appSupport: dir).id(for: zip), "zygisk_shamiko")
    }

    func testParseProp() {
        let prop = MagiskModules.parseProp("\u{FEFF}id=abc\r\nname=A = B\r\n# comment\nversion=v1")
        XCTAssertEqual(prop["id"], "abc")
        XCTAssertEqual(prop["name"], "A = B")
        XCTAssertEqual(prop["version"], "v1")
    }

    func testParseDeviceStates() {
        let out = """
        /data/adb/modules|trustusercerts:module.prop,system,
        /data/adb/modules|playintegrityfix:module.prop,update,zygisk,
        /data/adb/modules|old:module.prop,disable,
        /data/adb/modules_update|zygisk_shamiko:module.prop,zygisk,
        """
        let s = MagiskModules.parseDeviceStates(out)
        XCTAssertEqual(s["trustusercerts"], .active)
        XCTAssertEqual(s["playintegrityfix"], .pendingReboot)
        XCTAssertEqual(s["old"], .disabled)
        XCTAssertEqual(s["zygisk_shamiko"], .pendingReboot)
    }

    func testParseDevices() {
        let out = "List of devices attached\nemulator-5554\tdevice\nemulator-5556\toffline\nR58M\tdevice\n"
        XCTAssertEqual(ADB.parseDevices(out), ["emulator-5554", "R58M"])
    }

    func testShellQuoting() {
        XCTAssertEqual("key='zygisk'".shellQuoted, #"'key='\''zygisk'\'''"#)
    }

    // MARK: Apple silicon M1–M6

    func testRAMScalesWithMac() {
        let gb: UInt64 = 1_073_741_824
        XCTAssertEqual(JanusConfig.ramMB(hostBytes: 8 * gb), 2048)    // base M1 / M2
        XCTAssertEqual(JanusConfig.ramMB(hostBytes: 16 * gb), 3072)
        XCTAssertEqual(JanusConfig.ramMB(hostBytes: 24 * gb), 4096)
        XCTAssertEqual(JanusConfig.ramMB(hostBytes: 128 * gb), 4096)  // Max / Ultra
    }

    func testCPUCoresFitEveryChip() {
        XCTAssertEqual(JanusConfig.cpuCores(hostCores: 8), 4)    // M1
        XCTAssertEqual(JanusConfig.cpuCores(hostCores: 4), 2)
        XCTAssertEqual(JanusConfig.cpuCores(hostCores: 24), 4)   // Ultra
    }
}
