import SwiftUI

struct HeaderView: View {
    @Environment(PipelineEngine.self) private var engine
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: Janus.Space.l) {
            ClayIconWell(size: 64, radius: 20) {
                Image(scheme == .dark ? "LogoMarkNight" : "LogoMarkDay")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .padding(8)
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("JANUS")
                    .font(Janus.Font.display)
                    .tracking(6)
                    .foregroundStyle(Janus.Palette.textPrimary)
                Text("EMULATOR")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .tracking(3)
                    .foregroundStyle(Janus.Palette.textSecondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Janus Emulator")

            Spacer()

            pill
            ThemeSwitch()
        }
        .frame(height: 72)
    }

    @ViewBuilder private var pill: some View {
        if engine.isRunning {
            StatusPill(text: "Setting up", fill: Janus.Palette.lavender)
        } else if engine.hasFailure {
            StatusPill(text: "Needs attention", fill: Janus.Palette.coral)
        } else if engine.isReady {
            StatusPill(text: "Ready", fill: Janus.Palette.mint)
        } else {
            StatusPill(text: "\(engine.satisfiedCount)/\(engine.steps.count) ready",
                       fill: Janus.Palette.surfaceSunken, foreground: Janus.Palette.textPrimary)
        }
    }
}
