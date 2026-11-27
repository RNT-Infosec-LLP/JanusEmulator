#if DEBUG
import SwiftUI
import AppKit

/// Debug only: `Janus Emulator --snapshot <dir>` renders the main window in Day and Night to PNGs, then quits.
/// Used to review the UI without screen-recording permission.
@MainActor
enum SnapshotRenderer {
    static func runIfRequested() {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count else { return }
        let dir = URL(filePath: args[i + 1])
        Task { @MainActor in
            let engine = PipelineEngine()
            await engine.checkAll()
            for (name, scheme) in [("day", ColorScheme.light), ("night", ColorScheme.dark)] {
                let view = RootView()
                    .environment(engine)
                    .environment(\.colorScheme, scheme)
                    .environment(\.isSnapshot, true)
                    .frame(width: 960, height: 680)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                renderer.proposedSize = ProposedViewSize(width: 960, height: 680)
                if let image = renderer.nsImage,
                   let tiff = image.tiffRepresentation,
                   let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                    try? png.write(to: dir.appending(path: "janus-\(name).png"))
                }
            }
            exit(0)
        }
    }
}
#endif
