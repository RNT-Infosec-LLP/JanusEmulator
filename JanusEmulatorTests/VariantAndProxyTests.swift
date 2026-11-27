import XCTest
@testable import Janus_Emulator

final class VariantAndProxyTests: XCTestCase {
    // MARK: Variants

    func testStockSkipsEveryRootStep() {
        let stock = Set(Steps.steps(for: .stock).map(\.id))
        for rootOnly in ["magisk-apk", "patch-ramdisk", "magisk-app", "root-grant", "install-modules"] {
            XCTAssertFalse(stock.contains(rootOnly), rootOnly)
        }
        for shared in ["host", "create-avd", "first-boot", "install-apks", "verify"] {
            XCTAssertTrue(stock.contains(shared), shared)
        }
    }

    func testRootedRunsEveryStep() {
        XCTAssertEqual(Steps.steps(for: .rooted).count, Steps.all.count)
    }

    func testVariantsUseSeparateAVDs() {
        XCTAssertNotEqual(EmulatorVariant.rooted.avdName, EmulatorVariant.stock.avdName)
        XCTAssertEqual(EmulatorVariant(avdName: JanusConfig.stockAVDName), .stock)
        XCTAssertNil(EmulatorVariant(avdName: "SomethingElse"))
    }

    // MARK: Proxy

    func testLoopbackProxyMapsToEmulatorHostAlias() {
        XCTAssertEqual(ProxySettings(enabled: true, host: "127.0.0.1", port: 8080).deviceHostPort, "10.0.2.2:8080")
        XCTAssertEqual(ProxySettings(enabled: true, host: "localhost", port: 8081).deviceHostPort, "10.0.2.2:8081")
        XCTAssertEqual(ProxySettings(enabled: true, host: "192.168.1.20", port: 8080).deviceHostPort, "192.168.1.20:8080")
    }

    func testProxyValidation() {
        XCTAssertTrue(ProxySettings(enabled: true, host: "127.0.0.1", port: 8080).isValid)
        XCTAssertFalse(ProxySettings(enabled: true, host: "127.0.0.1", port: 0).isValid)
        XCTAssertFalse(ProxySettings(enabled: true, host: "a b", port: 8080).isValid)
        XCTAssertFalse(ProxySettings(enabled: true, host: "x;rm -rf /", port: 8080).isValid)
    }

    func testEmulatorArgumentsOnlyWhenEnabled() {
        XCTAssertEqual(TrafficProxy.emulatorArguments(ProxySettings(enabled: true, host: "127.0.0.1", port: 8080)),
                       ["-http-proxy", "http://127.0.0.1:8080"])
        XCTAssertEqual(TrafficProxy.emulatorArguments(ProxySettings(enabled: false)), [])
    }

    func testCertificateConversionPEMAndDER() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let pem = dir.appending(path: "ca.pem"), der = dir.appending(path: "ca.der"), key = dir.appending(path: "k.pem")
        let openssl = URL(filePath: "/usr/bin/openssl")
        let made = await ProcessRunner.run(openssl, ["req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", key.path,
                                                     "-out", pem.path, "-days", "1", "-subj", "/CN=Janus Test CA"])
        XCTAssertTrue(made.succeeded, made.output)
        _ = await ProcessRunner.run(openssl, ["x509", "-in", pem.path, "-outform", "DER", "-out", der.path])

        let a = try await TrafficProxy.convert(pem)
        let b = try await TrafficProxy.convert(der)
        XCTAssertEqual(a.hash, b.hash)
        XCTAssertEqual(a.hash.count, 8)
        XCTAssertTrue(String(decoding: b.pem, as: UTF8.self).contains("BEGIN CERTIFICATE"))

        let junk = dir.appending(path: "junk.txt")
        try Data("not a cert".utf8).write(to: junk)
        do { _ = try await TrafficProxy.convert(junk); XCTFail("should throw") } catch {}
    }

    func testProxySettingsRoundTrip() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let paths = Paths(home: dir, sdkRoot: dir, avdHome: dir, appSupport: dir, javaHome: nil)
        XCTAssertFalse(TrafficProxy.load(paths).enabled)
        let s = ProxySettings(enabled: true, host: "10.0.0.5", port: 8888, blockQUIC: false)
        try TrafficProxy.save(s, paths)
        XCTAssertEqual(TrafficProxy.load(paths), s)
    }
}
