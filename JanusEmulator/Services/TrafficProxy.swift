import Foundation

/// Where to send the emulator's traffic (Burp Suite, mitmproxy, Charles, …).
/// Saved to `~/Library/Application Support/JanusEmulator/proxy.json`, shared by the app and janus-mcp.
struct ProxySettings: Codable, Equatable, Sendable {
    var enabled = false
    var host = "127.0.0.1"
    var port = 8080
    /// Also block UDP 443 so QUIC / HTTP/3 falls back to TCP, which the proxy can see. Rooted only.
    var blockQUIC = true

    var hostPort: String { "\(host):\(port)" }

    /// The address the *device* uses. 127.0.0.1 on the Mac is 10.0.2.2 inside the emulator.
    var deviceHostPort: String {
        let loopback = ["127.0.0.1", "localhost", "::1", "0.0.0.0"].contains(host.lowercased())
        return "\(loopback ? "10.0.2.2" : host):\(port)"
    }

    var isValid: Bool {
        (1...65535).contains(port)
            && !host.isEmpty
            && host.range(of: #"^[A-Za-z0-9.\-:]+$"#, options: .regularExpression) != nil
    }
}

/// Routes emulator traffic through a proxy.
///
/// Two layers, so nothing slips past:
/// 1. **Emulator level** – `emulator -http-proxy` makes the emulator's network stack send every TCP
///    connection through the proxy, including apps that ignore Android's proxy setting. Needs a (re)start.
/// 2. **Android level** – `settings put global http_proxy` applies immediately to a running emulator,
///    for apps that honour the system proxy.
/// On rooted emulators it can also install the proxy's CA certificate as a trusted system CA
/// (through the AlwaysTrustUserCerts module) and block QUIC.
enum TrafficProxy {
    static func settingsURL(_ paths: Paths) -> URL { paths.appSupport.appending(path: "proxy.json") }

    static func load(_ paths: Paths) -> ProxySettings {
        (try? JSONDecoder().decode(ProxySettings.self, from: Data(contentsOf: settingsURL(paths)))) ?? ProxySettings()
    }

    static func save(_ settings: ProxySettings, _ paths: Paths) throws {
        try FileManager.default.createDirectory(at: paths.appSupport, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(settings).write(to: settingsURL(paths), options: .atomic)
    }

    /// Extra emulator arguments for launch.
    static func emulatorArguments(_ settings: ProxySettings) -> [String] {
        guard settings.enabled, settings.isValid else { return [] }
        return ["-http-proxy", "http://\(settings.hostPort)"]
    }

    /// Applies (or clears) the Android-level proxy on a running emulator. Returns lines for the log.
    @discardableResult
    static func applyLive(_ settings: ProxySettings, adb: ADB) async -> [String] {
        var log: [String] = []
        let rooted = await adb.hasRoot()
        if settings.enabled, settings.isValid {
            _ = await adb.shell("settings put global http_proxy \(settings.deviceHostPort)", timeout: 15)
            log.append("Android proxy set to \(settings.deviceHostPort).")
        } else {
            _ = await adb.shell("settings put global http_proxy :0", timeout: 15)
            log.append("Android proxy cleared.")
        }
        if rooted {
            // Idempotent: delete our rules first, then re-add if wanted.
            let rule = "OUTPUT -p udp --dport 443 -j REJECT -m comment --comment janus-quic"
            let cmd = """
            for t in iptables ip6tables; do while $t -D \(rule) 2>/dev/null; do :; done; done; \
            \(settings.enabled && settings.blockQUIC ? "for t in iptables ip6tables; do $t -I \(rule); done" : "true")
            """
            _ = await adb.su(cmd, timeout: 15)
            if settings.enabled && settings.blockQUIC { log.append("QUIC (UDP 443) blocked so HTTP/3 falls back to TCP.") }
        }
        return log
    }

    /// Whether the running emulator was launched with `-http-proxy` matching these settings.
    static func emulatorLevelActive(_ settings: ProxySettings, avdName: String) async -> Bool {
        let r = await ProcessRunner.run(URL(filePath: "/bin/ps"), ["-axo", "command"], timeout: 5)
        return r.output.split(whereSeparator: \.isNewline).contains { line in
            line.contains("-avd \(avdName)") && line.contains("-http-proxy http://\(settings.hostPort)")
        }
    }

    // MARK: CA certificate

    struct CAResult: Sendable { let message: String; let needsReboot: Bool }

    /// Installs a proxy CA certificate (PEM or DER, e.g. Burp's `cacert.der` or mitmproxy's
    /// `mitmproxy-ca-cert.pem`).
    /// - Rooted: copied into the user CA store; the AlwaysTrustUserCerts module promotes it to a
    ///   system CA on the next boot, so apps trust it without opting in.
    /// - Stock: copied to /sdcard/Download for the user to install in Settings (apps targeting
    ///   Android 7+ only trust it if they opt in).
    static func installCA(_ certificate: URL, adb: ADB) async throws -> CAResult {
        let (pem, hash) = try await convert(certificate)
        let tmp = FileManager.default.temporaryDirectory.appending(path: "\(hash).0")
        try pem.write(to: tmp)
        defer { try? FileManager.default.removeItem(at: tmp) }

        if await adb.hasRoot() {
            let remoteTmp = "/data/local/tmp/\(hash).0"
            let push = await adb.run(["push", tmp.path, remoteTmp], timeout: 60)
            guard push.succeeded else { throw StepError.failed("Couldn’t copy the certificate: \(push.output)") }
            let dir = "/data/misc/user/0/cacerts-added"
            let r = await adb.su("""
            mkdir -p \(dir) && cp \(remoteTmp) \(dir)/\(hash).0 && chmod 644 \(dir)/\(hash).0 && \
            chown system:system \(dir)/\(hash).0 2>/dev/null; rm -f \(remoteTmp); ls -l \(dir)/\(hash).0
            """, timeout: 30)
            guard r.output.contains("\(hash).0") else { throw StepError.failed("Couldn’t install the certificate: \(r.output)") }
            return CAResult(message: "Installed CA \(hash).0. Reboot the emulator so AlwaysTrustUserCerts makes it a system CA.",
                            needsReboot: true)
        } else {
            let remote = "/sdcard/Download/janus-proxy-ca.crt"
            let push = await adb.run(["push", tmp.path, remote], timeout: 60)
            guard push.succeeded else { throw StepError.failed("Couldn’t copy the certificate: \(push.output)") }
            return CAResult(message: """
            Copied to \(remote). On the emulator open Settings → Security & privacy → More security settings → \
            Encryption & credentials → Install a certificate → CA certificate. Stock Android only lets apps trust \
            user CAs if they opt in; use the rooted emulator to intercept every app.
            """, needsReboot: false)
        }
    }

    /// Converts a PEM/DER certificate to PEM and returns its Android file name hash (`subject_hash_old`).
    static func convert(_ certificate: URL) async throws -> (pem: Data, hash: String) {
        let openssl = URL(filePath: "/usr/bin/openssl")
        for format in ["PEM", "DER"] {
            let pem = await ProcessRunner.run(openssl, ["x509", "-inform", format, "-in", certificate.path, "-outform", "PEM"], timeout: 15)
            guard pem.succeeded, pem.output.contains("BEGIN CERTIFICATE") else { continue }
            let hash = await ProcessRunner.run(openssl, ["x509", "-inform", format, "-in", certificate.path, "-subject_hash_old", "-noout"], timeout: 15)
            let value = hash.output.trimmingCharacters(in: .whitespacesAndNewlines)
            guard hash.succeeded, value.range(of: #"^[0-9a-f]{8}$"#, options: .regularExpression) != nil else { continue }
            return (Data(pem.output.utf8), value)
        }
        throw StepError.failed("That file isn’t a PEM or DER certificate.")
    }
}
