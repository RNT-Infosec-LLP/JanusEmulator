import SwiftUI

/// Clay elevation levels (DESIGN.md §3.1).
enum ClayLevel {
    case raised, raisedSmall, sunken
}

/// Draws a clay surface behind the content: fill + inner highlight + inner shadow + outer shadows.
struct ClayBackground: ViewModifier {
    var level: ClayLevel
    var radius: CGFloat
    var fill: AnyShapeStyle

    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    private var isDark: Bool { scheme == .dark }
    private var boost: Double { contrast == .increased ? 2 : 1 }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content.background {
            ZStack {
                shape.fill(fill)
                if level == .sunken {
                    innerShadow(shape, color: isDark ? .black.opacity(0.5 * boost) : Self.navy.opacity(0.14 * boost),
                                x: 5, y: 6, blur: 10)
                } else {
                    innerShadow(shape, color: isDark ? .white.opacity(0.05) : .white.opacity(0.9),
                                x: 4, y: 4, blur: 8)
                    innerShadow(shape, color: isDark ? .black.opacity(0.35 * boost) : Self.navy.opacity(0.08 * boost),
                                x: -4, y: -5, blur: 10)
                }
                if contrast == .increased {
                    shape.strokeBorder(isDark ? Color.white.opacity(0.2) : Janus.Palette.ink.opacity(0.2), lineWidth: 1)
                }
            }
            .compositingGroup()
            .shadow(color: darkShadow.color, radius: darkShadow.blur / 2, x: darkShadow.offset, y: darkShadow.offset)
            .shadow(color: lightShadow.color, radius: lightShadow.blur / 2, x: -lightShadow.offset, y: -lightShadow.offset)
        }
    }

    private static let navy = Color(red: 0x28 / 255, green: 0x32 / 255, blue: 0x64 / 255)

    private var darkShadow: (color: Color, blur: CGFloat, offset: CGFloat) {
        switch level {
        case .raised: (isDark ? .black.opacity(0.55) : Self.navy.opacity(0.18), 30, 14)
        case .raisedSmall: (isDark ? .black.opacity(0.45) : Self.navy.opacity(0.14), 16, 7)
        case .sunken: (.clear, 0, 0)
        }
    }

    private var lightShadow: (color: Color, blur: CGFloat, offset: CGFloat) {
        switch level {
        case .raised: (isDark ? .white.opacity(0.04) : .white, 24, 10)
        case .raisedSmall: (isDark ? .white.opacity(0.03) : .white, 14, 6)
        case .sunken: (.clear, 0, 0)
        }
    }

    /// SwiftUI on macOS 14 has no inset shadow, so blur a stroke and mask it to the shape.
    /// Positive x/y puts the shadow on the top-left edge, negative on the bottom-right.
    private func innerShadow(_ shape: RoundedRectangle, color: Color, x: CGFloat, y: CGFloat, blur: CGFloat) -> some View {
        shape
            .stroke(color, lineWidth: blur)
            .blur(radius: blur / 2)
            .offset(x: x, y: y)
            .mask(shape)
    }
}

extension View {
    func clay(_ level: ClayLevel = .raised, radius: CGFloat = Janus.Radius.card,
              fill: some ShapeStyle = Janus.Palette.surface) -> some View {
        modifier(ClayBackground(level: level, radius: radius, fill: AnyShapeStyle(fill)))
    }
}
