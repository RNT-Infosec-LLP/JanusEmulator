import SwiftUI

@main
struct JanusEmulatorApp: App {
    @State private var engine = PipelineEngine()

    init() {
        #if DEBUG
        SnapshotRenderer.runIfRequested()
        #endif
    }

    var body: some Scene {
        Window("Janus Emulator", id: "main") {
            RootView()
                .environment(engine)
                .frame(width: 960, height: 680)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands {
            // Single window, no documents, no settings (SDD §7.1).
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .appSettings) {}
        }
    }
}
