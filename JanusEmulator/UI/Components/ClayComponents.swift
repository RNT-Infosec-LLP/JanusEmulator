import SwiftUI

// MARK: - Card

struct ClayCard<Content: View>: View {
    var title: String?
    var trailing: AnyView?
    @ViewBuilder var content: Content

    init(_ title: String? = nil, trailing: AnyView? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.trailing = trailing
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Janus.Space.l) {
            if title != nil || trailing != nil {
                HStack {
                    if let title { SectionLabel(title) }
                    Spacer()
                    trailing
                }
            }
            content
        }
        .padding(Janus.Space.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .clay(.raised, radius: Janus.Radius.card)
    }
}

struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased())
            .font(Janus.Font.caption)
            .tracking(1.5)
            .foregroundStyle(Janus.Palette.textSecondary)
    }
}

// MARK: - Buttons

struct ClayButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, danger }
    var kind: Kind = .primary
    var height: CGFloat = 44

    func makeBody(configuration: Configuration) -> some View {
        StyledBody(configuration: configuration, kind: kind, height: height)
    }

    private struct StyledBody: View {
        let configuration: Configuration
        let kind: Kind
        let height: CGFloat
        @Environment(\.isEnabled) private var isEnabled
        @State private var hovering = false

        var body: some View {
            let pressed = configuration.isPressed
            configuration.label
                .font(Janus.Font.headline)
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(labelColor)
                .padding(.horizontal, Janus.Space.l)
                .frame(height: height)
                .frame(maxWidth: .infinity)
                .clay(pressed || !isEnabled ? .sunken : .raisedSmall, radius: Janus.Radius.button, fill: fill)
                .brightness(hovering && isEnabled && !pressed ? 0.04 : 0)
                .scaleEffect(pressed ? 0.97 : 1)
                .animation(.easeOut(duration: 0.12), value: pressed)
                .onHover { hovering = $0 }
                .contentShape(RoundedRectangle(cornerRadius: Janus.Radius.button, style: .continuous))
        }

        private var labelColor: Color {
            guard isEnabled else { return Janus.Palette.textTertiary }
            return kind == .secondary ? Janus.Palette.textPrimary : Janus.Palette.ink
        }

        private var fill: AnyShapeStyle {
            guard isEnabled else { return AnyShapeStyle(Janus.Palette.surfaceSunken) }
            switch kind {
            case .primary: return AnyShapeStyle(Janus.Palette.primaryGradient)
            case .secondary: return AnyShapeStyle(Janus.Palette.surface)
            case .danger: return AnyShapeStyle(Janus.Palette.coral)
            }
        }
    }
}

extension ButtonStyle where Self == ClayButtonStyle {
    static var clayPrimary: ClayButtonStyle { .init(kind: .primary) }
    static var claySecondary: ClayButtonStyle { .init(kind: .secondary) }
    static var clayDanger: ClayButtonStyle { .init(kind: .danger) }
}

// MARK: - Icon well

struct ClayIconWell<Content: View>: View {
    var size: CGFloat = 36
    var radius: CGFloat? = nil
    @ViewBuilder var content: Content

    var body: some View {
        content
            .frame(width: size, height: size)
            .clay(.sunken, radius: radius ?? size / 2, fill: Janus.Palette.surfaceSunken)
    }
}

// MARK: - Progress ring

struct ClayProgressRing: View {
    /// nil = indeterminate
    var progress: Double?
    var size: CGFloat = 22
    var showsPercent = false
    @State private var spin = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().stroke(Janus.Palette.surfaceSunken, lineWidth: 3)
            Circle()
                .trim(from: 0, to: progress.map { max(0.02, min(1, $0)) } ?? 0.25)
                .stroke(Janus.Palette.primaryGradient, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90 + (progress == nil && spin ? 360 : 0)))
        }
        .frame(width: size, height: size)
        .overlay(alignment: .trailing) {
            if showsPercent, let progress {
                Text("\(Int(progress * 100))%")
                    .font(Janus.Font.caption)
                    .foregroundStyle(Janus.Palette.textSecondary)
                    .fixedSize()
                    .offset(x: -size - 6)
            }
        }
        .onAppear {
            guard progress == nil, !reduceMotion else { return }
            withAnimation(.linear(duration: 1).repeatForever(autoreverses: false)) { spin = true }
        }
    }
}

// MARK: - Status pill

struct StatusPill: View {
    let text: String
    let fill: Color
    var foreground: Color = Janus.Palette.ink

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(foreground.opacity(0.75)).frame(width: 7, height: 7)
            Text(text).font(Janus.Font.caption.weight(.semibold))
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, 12)
        .frame(height: 28)
        .background(Capsule().fill(fill))
        .accessibilityElement(children: .combine)
    }
}
