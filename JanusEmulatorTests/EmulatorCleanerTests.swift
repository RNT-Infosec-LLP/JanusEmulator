import XCTest
@testable import Janus_Emulator

final class EmulatorCleanerTests: XCTestCase {
    private var root: URL!
    private var paths: Paths!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "janus-cleaner-\(UUID().uuidString)")
        let avdHome = root.appending(path: ".android/avd")
        let sdk = root.appending(path: "Library/Android/sdk")
        paths = Paths(home: root, sdkRoot: sdk, avdHome: avdHome,
                      appSupport: root.appending(path: "Library/Application Support/JanusEmulator"), javaHome: nil)

        try make(avdHome.appending(path: "\(JanusConfig.avdName).avd/userdata-qemu.img"), bytes: 4096)
        try make(avdHome.appending(path: "\(JanusConfig.avdName).ini"))
        try make(avdHome.appending(path: "\(JanusConfig.stockAVDName).avd/config.ini"))
        try make(avdHome.appending(path: "\(JanusConfig.stockAVDName).ini"))
        try make(paths.patchedRamdisk, bytes: 4096)
        try make(paths.appSupport.appending(path: "proxy.json"))
        // Not Janus's: must survive.
        try make(avdHome.appending(path: "RootedPixel.avd/config.ini"))
        try make(avdHome.appending(path: "RootedPixel.ini"))
        try make(paths.systemImage.appending(path: "ramdisk.img"))
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func make(_ url: URL, bytes: Int = 1) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(count: bytes).write(to: url)
    }

    private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    func testListsOnlyJanusFiles() {
        let names = EmulatorCleaner.items(paths).map(\.url.lastPathComponent)
        XCTAssertEqual(Set(names), ["\(JanusConfig.avdName).avd", "\(JanusConfig.avdName).ini",
                                     "\(JanusConfig.stockAVDName).avd", "\(JanusConfig.stockAVDName).ini",
                                     "JanusEmulator"])
        XCTAssertGreaterThan(EmulatorCleaner.size(of: EmulatorCleaner.items(paths)), 0)
    }

    func testDeleteRemovesJanusFilesAndKeepsTheRest() throws {
        try EmulatorCleaner.delete(EmulatorCleaner.items(paths), log: { _ in })
        XCTAssertFalse(exists(paths.avdHome.appending(path: "\(JanusConfig.avdName).avd")))
        XCTAssertFalse(exists(paths.avdHome.appending(path: "\(JanusConfig.stockAVDName).ini")))
        XCTAssertFalse(exists(paths.appSupport))
        XCTAssertTrue(exists(paths.avdHome.appending(path: "RootedPixel.avd/config.ini")))
        XCTAssertTrue(exists(paths.avdHome.appending(path: "RootedPixel.ini")))
        XCTAssertTrue(exists(paths.systemImage.appending(path: "ramdisk.img")))
        XCTAssertTrue(EmulatorCleaner.items(paths).isEmpty)
    }

    func testMissingFilesAreSkipped() throws {
        try FileManager.default.removeItem(at: paths.avdHome.appending(path: "\(JanusConfig.stockAVDName).avd"))
        XCTAssertFalse(EmulatorCleaner.items(paths).contains { $0.url.lastPathComponent == "\(JanusConfig.stockAVDName).avd" })
        XCTAssertNoThrow(try EmulatorCleaner.delete(EmulatorCleaner.items(paths), log: { _ in }))
    }
}
