import SwiftUI

/// Three-way Auto / Day / Night switch that lives in the header (DESIGN.md §5).
struct ThemeSwitch: View {
    @AppStorage("janus.appearance") private var mode: AppearanceMode = .auto
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppearanceMode.allCases) { option in
                let selected = option == mode
                Button {
                    withAnimation(.easeInOut(duration: 0.35)) { mode = option }
                } label: {
                    Image(systemName: option.symbol)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(selected ? Janus.Palette.ink : Janus.Palette.textSecondary)
                        .frame(width: 34, height: 28)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(scheme == .dark ? Janus.Palette.lavender : Janus.Palette.cyan)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(option.label)
                .accessibilityLabel("\(option.label) theme")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(5)
        .clay(.sunken, radius: 14, fill: Janus.Palette.surfaceSunken)
        .onChange(of: mode, initial: true) { _, newValue in newValue.apply() }
    }
}
