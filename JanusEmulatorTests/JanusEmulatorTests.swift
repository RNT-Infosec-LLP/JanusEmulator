import XCTest
@testable import Janus_Emulator

final class JanusEmulatorTests: XCTestCase {
    func testJavaVersionParsing() {
        XCTAssertEqual(JavaStep.majorVersion(#"openjdk version "17.0.12" 2024-07-16"#), 17)
        XCTAssertEqual(JavaStep.majorVersion(#"java version "1.8.0_401""#), 8)
        XCTAssertEqual(JavaStep.majorVersion(#"openjdk version "21" 2023-09-19"#), 21)
        XCTAssertNil(JavaStep.majorVersion("garbage"))
    }

    func testStepIDsAreUnique() {
        let ids = Steps.all.map(\.id)
        XCTAssertEqual(ids.count, Set(ids).count)
    }

    func testPrerequisitesComeBeforeEmulatorSteps() {
        let groups = Steps.all.map(\.group)
        let firstEmulator = groups.firstIndex(of: .emulator) ?? groups.count
        XCTAssertFalse(groups[firstEmulator...].contains(.prerequisites))
    }

    func testMagiskURLIsPinnedToConfiguredVersion() {
        XCTAssertTrue(JanusConfig.magiskURL.absoluteString.hasSuffix("/v\(JanusConfig.magiskVersion)/Magisk-v\(JanusConfig.magiskVersion).apk"))
    }
}
