import SwiftUI

/// Clay segmented control: a sunken track with the selected segment raised and filled.
struct ClaySegmented<Value: Hashable & Identifiable>: View {
    let options: [Value]
    @Binding var selection: Value
    let label: (Value) -> String
    let symbol: (Value) -> String
    var height: CGFloat = 36

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options) { option in
                let selected = option == selection
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { selection = option }
                } label: {
                    Label(label(option), systemImage: symbol(option))
                        .font(Janus.Font.headline)
                        .foregroundStyle(selected ? Janus.Palette.ink : Janus.Palette.textSecondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: height - 10)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Janus.Palette.primaryGradient)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(5)
        .clay(.sunken, radius: 16, fill: Janus.Palette.surfaceSunken)
        .opacity(isEnabled ? 1 : 0.6)
    }
}

/// Clay text field: sunken well with a plain field inside.
struct ClayTextField: View {
    let title: String
    @Binding var text: String
    var prompt: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel(title)
            TextField(title, text: $text, prompt: Text(prompt))
                .textFieldStyle(.plain)
                .font(Janus.Font.body)
                .foregroundStyle(Janus.Palette.textPrimary)
                .padding(.horizontal, Janus.Space.m)
                .frame(height: 36)
                .clay(.sunken, radius: 12, fill: Janus.Palette.surfaceSunken)
        }
    }
}
