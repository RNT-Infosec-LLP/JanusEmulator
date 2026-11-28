import SwiftUI
import AppKit

/// Launch / Stop / Root shell (SDD §6.2), plus the MCP server path for AI agents.
struct EmulatorControlCard: View {
    @Environment(PipelineEngine.self) private var engine
    @State private var state: EmulatorController.State = .stopped
    @State private var busy = false
    @State private var copied = false
    @State private var showProxy = false
    @State private var proxy = ProxySettings()
    @State private var confirmClear = false
    @State private var clearItems: [EmulatorCleaner.Item] = []
    @State private var clearSize: Int64 = 0

    var body: some View {
        ClayCard("Emulator", trailing: AnyView(statePill)) {
            HStack(spacing: Janus.Space.l) {
                ClayIconWell(size: 52, radius: 16) {
                    Image(systemName: "iphone.gen3")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(Janus.Palette.textSecondary)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(JanusConfig.deviceDisplayName) · \(JanusConfig.androidVersion)")
                        .font(Janus.Font.title)
                        .foregroundStyle(Janus.Palette.textPrimary)
                    Text(engine.variant == .rooted
                         ? "Rooted · Magisk \(JanusConfig.magiskVersion) · \(Payload.modules.count) modules · \(Payload.apks.count) apps"
                         : "Stock · not rooted · \(Payload.apks.count) apps")
                        .font(Janus.Font.body)
                        .foregroundStyle(Janus.Palette.textSecondary)
                }
                Spacer()
            }

            HStack(spacing: Janus.Space.m) {
                Button { launch() } label: { Label("Launch", systemImage: "play.fill") }
                    .buttonStyle(.clayPrimary)
                    .disabled(state != .stopped)
                Button { act { await $0.stop() } } label: { Label("Stop", systemImage: "stop.fill") }
                    .buttonStyle(.clayDanger)
                    .disabled(state == .stopped)
                Button { openShell() } label: {
                    Label(engine.variant == .rooted ? "Root shell" : "Shell", systemImage: "terminal.fill")
                }
                    .buttonStyle(.claySecondary)
                    .disabled(state != .running)
            }
            .disabled(!engine.isReady || busy)

            Button { showProxy = true } label: {
                HStack(spacing: Janus.Space.s) {
                    Image(systemName: "point.3.connected.trianglepath.dotted")
                    Text("Traffic proxy").font(Janus.Font.headline)
                    Spacer()
                    StatusPill(text: proxy.enabled ? proxy.hostPort : "Off",
                               fill: proxy.enabled ? Janus.Palette.cyan : Janus.Palette.surfaceSunken,
                               foreground: proxy.enabled ? Janus.Palette.ink : Janus.Palette.textPrimary)
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(Janus.Palette.textPrimary)
                .padding(.horizontal, Janus.Space.m)
                .frame(height: 44)
                .clay(.raisedSmall, radius: Janus.Radius.pill)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $showProxy, onDismiss: { Task { await refreshProxy() } }) { ProxySheet() }

            HStack(spacing: Janus.Space.s) {
                Text(engine.isReady ? "AI agents: connect with the MCP server." : "Finish setup to launch the emulator.")
                    .font(Janus.Font.caption)
                    .foregroundStyle(Janus.Palette.textTertiary)
                Spacer()
                Button(copied ? "Copied" : "Copy MCP path") { copyMCPPath() }
                    .buttonStyle(.plain)
                    .font(Janus.Font.caption.weight(.semibold))
                    .foregroundStyle(Janus.Palette.textSecondary)
                    .help(Self.mcpPath)
            }

            HStack(spacing: Janus.Space.s) {
                Text("Remove both Janus emulators and all their files. Set Up rebuilds them.")
                    .font(Janus.Font.caption)
                    .foregroundStyle(Janus.Palette.textTertiary)
                Spacer()
                Button { Task { await prepareClear() } } label: {
                    Label("Clear cache & files", systemImage: "trash.fill")
                }
                    .buttonStyle(.clayDanger)
                    .disabled(engine.isRunning || busy)
                    .help("Deletes the Janus emulators, their data, the patched ramdisk, downloads and logs")
            }
        }
        .confirmationDialog(clearItems.isEmpty ? "Nothing to clear" : "Clear cache & files?",
                            isPresented: $confirmClear, titleVisibility: .visible) {
            if !clearItems.isEmpty {
                Button("Delete \(EmulatorCleaner.formatted(clearSize))", role: .destructive) { clear() }
            }
            Button(clearItems.isEmpty ? "OK" : "Cancel", role: .cancel) {}
        } message: {
            Text(clearMessage)
        }
        .task(id: "\(engine.isReady)-\(engine.variant)") { await refreshProxy(); await pollState() }
    }

    private var clearMessage: String {
        guard !clearItems.isEmpty else { return "No Janus emulator files were found." }
        return "This stops any running Janus emulator and permanently deletes:\n\n"
            + clearItems.map { "• \($0.label)" }.joined(separator: "\n")
            + "\n\nApps, files and root settings inside the emulators are lost. This can’t be undone. "
            + "The Android SDK, the system image and emulators you made in Android Studio are kept."
    }

    /// Lists what would be removed and its size, then asks for confirmation.
    private func prepareClear() async {
        let paths: Paths
        if let p = engine.paths { paths = p } else { paths = await Paths.resolve() }
        let items = EmulatorCleaner.items(paths)
        clearItems = items
        clearSize = await Task.detached { EmulatorCleaner.size(of: items) }.value
        confirmClear = true
    }

    private func clear() {
        busy = true
        Task {
            await engine.clearCacheAndFiles()
            state = await controller().status().state
            await refreshProxy()
            busy = false
        }
    }

    private var statePill: some View {
        switch state {
        case .stopped: StatusPill(text: "Stopped", fill: Janus.Palette.surfaceSunken, foreground: Janus.Palette.textPrimary)
        case .booting: StatusPill(text: "Booting", fill: Janus.Palette.lavender)
        case .running: StatusPill(text: "Running", fill: Janus.Palette.mint)
        }
    }

    static var mcpPath: String {
        Bundle.main.bundleURL.appending(path: "Contents/MacOS/janus-mcp").path
    }

    private func controller() async -> EmulatorController {
        let avd = engine.variant.avdName
        if let paths = engine.paths { return EmulatorController(paths: paths, avdName: avd) }
        return EmulatorController(paths: await Paths.resolve(), avdName: avd)
    }

    private func refreshProxy() async {
        let paths: Paths
        if let p = engine.paths { paths = p } else { paths = await Paths.resolve() }
        proxy = TrafficProxy.load(paths)
    }

    /// Starts the emulator, then re-applies the Android-level proxy once it has booted.
    private func launch() {
        act { c in
            try await c.start()
            let adb = try await c.waitUntilBooted()
            _ = await c.applyProxy(to: adb)
        }
    }

    private func act(_ work: @escaping @Sendable (EmulatorController) async throws -> Void) {
        busy = true
        Task {
            let c = await controller()
            do { try await work(c) } catch { engine.append(.error, error.localizedDescription, step: nil) }
            state = await c.status().state
            busy = false
        }
    }

    /// Polls every 3 s while the card is on screen (SDD §6.2).
    private func pollState() async {
        while !Task.isCancelled {
            state = await controller().status().state
            try? await Task.sleep(for: .seconds(3))
        }
    }

    private func openShell() {
        let rooted = engine.variant == .rooted
        Task {
            guard let adb = await controller().device() else { return }
            let command = "\(adb.paths.adb.path.shellQuoted) -s \(adb.serial) shell\(rooted ? " -t su" : "")"
            let escaped = command.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            let script = "tell application \"Terminal\"\nactivate\ndo script \"\(escaped)\"\nend tell"
            var error: NSDictionary?
            NSAppleScript(source: script)?.executeAndReturnError(&error)
            if let error { engine.append(.error, "Couldn’t open Terminal: \(error)", step: nil) }
        }
    }

    private func copyMCPPath() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(Self.mcpPath, forType: .string)
        copied = true
        Task { try? await Task.sleep(for: .seconds(2)); copied = false }
    }
}
