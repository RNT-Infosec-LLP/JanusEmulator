import SwiftUI
import AppKit

/// Traffic proxy settings: send all emulator traffic to Burp / mitmproxy / Charles, install their CA.
struct ProxySheet: View {
    @Environment(PipelineEngine.self) private var engine
    @Environment(\.dismiss) private var dismiss

    @State private var settings = ProxySettings()
    @State private var hostText = ""
    @State private var portText = ""
    @State private var message: String?
    @State private var working = false

    var body: some View {
        VStack(alignment: .leading, spacing: Janus.Space.xl) {
            HStack(spacing: Janus.Space.m) {
                ClayIconWell(size: 44, radius: 14) {
                    Image(systemName: "point.3.connected.trianglepath.dotted")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Janus.Palette.textSecondary)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Traffic proxy").font(Janus.Font.title).foregroundStyle(Janus.Palette.textPrimary)
                    Text("Send all emulator traffic through Burp, mitmproxy or Charles.")
                        .font(Janus.Font.body).foregroundStyle(Janus.Palette.textSecondary)
                }
            }

            Toggle(isOn: $settings.enabled) {
                Text("Proxy all traffic").font(Janus.Font.headline).foregroundStyle(Janus.Palette.textPrimary)
            }
            .toggleStyle(.switch)
            .tint(Janus.Palette.cyan)

            HStack(spacing: Janus.Space.m) {
                ClayTextField(title: "Host", text: $hostText, prompt: "127.0.0.1")
                ClayTextField(title: "Port", text: $portText, prompt: "8080").frame(width: 110)
            }
            .disabled(!settings.enabled)
            .opacity(settings.enabled ? 1 : 0.5)

            if engine.variant == .rooted {
                Toggle(isOn: $settings.blockQUIC) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Block QUIC (HTTP/3)").font(Janus.Font.headline).foregroundStyle(Janus.Palette.textPrimary)
                        Text("Forces apps back to TCP so the proxy sees them.")
                            .font(Janus.Font.caption).foregroundStyle(Janus.Palette.textSecondary)
                    }
                }
                .toggleStyle(.switch)
                .tint(Janus.Palette.cyan)
                .disabled(!settings.enabled)
            }

            VStack(alignment: .leading, spacing: Janus.Space.s) {
                SectionLabel("CA certificate")
                Text(engine.variant == .rooted
                     ? "Installs your proxy’s CA as a trusted system certificate, so every app accepts it. Needs the emulator running."
                     : "Copies your proxy’s CA to the emulator for you to install. Stock Android apps only trust it if they opt in.")
                    .font(Janus.Font.caption)
                    .foregroundStyle(Janus.Palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Choose certificate…") { chooseCertificate() }
                    .buttonStyle(ClayButtonStyle(kind: .secondary, height: 36))
                    .frame(width: 200)
            }

            if let message {
                Text(message)
                    .font(Janus.Font.caption)
                    .foregroundStyle(Janus.Palette.textPrimary)
                    .padding(Janus.Space.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .clay(.sunken, radius: 12, fill: Janus.Palette.surfaceSunken)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: Janus.Space.m) {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(ClayButtonStyle(kind: .secondary, height: 40))
                    .frame(width: 120)
                    .keyboardShortcut(.cancelAction)
                Button("Save") { save() }
                    .buttonStyle(ClayButtonStyle(kind: .primary, height: 40))
                    .frame(width: 120)
                    .keyboardShortcut(.defaultAction)
                    .disabled(working || (settings.enabled && !draft.isValid))
            }
        }
        .padding(Janus.Space.xxl)
        .frame(width: 520)
        .background(Janus.Palette.bg)
        .fontDesign(.rounded)
        .task { await load() }
    }

    private var draft: ProxySettings {
        var s = settings
        s.host = hostText.trimmingCharacters(in: .whitespaces)
        s.port = Int(portText.trimmingCharacters(in: .whitespaces)) ?? 0
        return s
    }

    private func paths() async -> Paths {
        if let p = engine.paths { return p }
        return await Paths.resolve()
    }

    private func load() async {
        settings = TrafficProxy.load(await paths())
        hostText = settings.host
        portText = String(settings.port)
    }

    private func save() {
        working = true
        let new = draft
        Task {
            defer { working = false }
            let paths = await paths()
            let old = TrafficProxy.load(paths)
            do { try TrafficProxy.save(new, paths) } catch {
                message = "Couldn’t save: \(error.localizedDescription)"; return
            }
            engine.append(.info, new.enabled ? "Proxy set to \(new.hostPort)." : "Proxy turned off.", step: nil)

            let avd = engine.variant.avdName
            guard let adb = await ADB.findEmulator(paths: paths, avdName: avd) else { dismiss(); return }
            for line in await TrafficProxy.applyLive(new, adb: adb) { engine.append(.info, line, step: nil) }
            let emulatorLevel = await TrafficProxy.emulatorLevelActive(new, avdName: avd)
            if (new.enabled && !emulatorLevel) || (!new.enabled && old.enabled) {
                engine.append(.info, "Restart the emulator so apps that ignore the system proxy are \(new.enabled ? "captured" : "released") too.", step: nil)
            }
            dismiss()
        }
    }

    private func chooseCertificate() {
        let panel = NSOpenPanel()
        panel.title = "Choose your proxy’s CA certificate"
        panel.message = "Burp: cacert.der · mitmproxy: mitmproxy-ca-cert.pem · Charles: charles-ssl-proxying-certificate.pem"
        panel.allowedContentTypes = [.x509Certificate, .data]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        working = true
        Task {
            defer { working = false }
            let paths = await paths()
            guard let adb = await ADB.findEmulator(paths: paths, avdName: engine.variant.avdName), await adb.isBooted() else {
                message = "Start the emulator first, then install the certificate."
                return
            }
            do {
                let result = try await TrafficProxy.installCA(url, adb: adb)
                message = result.message
                engine.append(.info, result.message, step: nil)
            } catch {
                message = error.localizedDescription
            }
        }
    }
}
