import SwiftUI
import AppKit

/// Design tokens from docs/DESIGN.md. Colors live in Assets.xcassets/Colors with Any/Dark variants.
enum Janus {
    enum Palette {
        static let bg = Color("Colors/Bg")
        static let surface = Color("Colors/Surface")
        static let surfaceSunken = Color("Colors/SurfaceSunken")
        static let textPrimary = Color("Colors/TextPrimary")
        static let textSecondary = Color("Colors/TextSecondary")
        static let textTertiary = Color("Colors/TextTertiary")
        static let logText = Color("Colors/LogText")

        static let cyan = Color("Colors/PastelCyan")
        static let mint = Color("Colors/PastelMint")
        static let lavender = Color("Colors/PastelLavender")
        static let blush = Color("Colors/PastelBlush")
        static let peach = Color("Colors/PastelPeach")
        static let butter = Color("Colors/PastelButter")
        static let coral = Color("Colors/PastelCoral")
        static let ink = Color("Colors/Ink")

        static let primaryGradient = LinearGradient(
            colors: [cyan, lavender], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    enum Radius {
        static let card: CGFloat = 28
        static let button: CGFloat = 22
        static let pill: CGFloat = 18
        static let well: CGFloat = 16
    }

    enum Space {
        static let xs: CGFloat = 4, s: CGFloat = 8, m: CGFloat = 12, l: CGFloat = 16
        static let xl: CGFloat = 24, xxl: CGFloat = 32, xxxl: CGFloat = 48
    }

    enum Font {
        static let display = SwiftUI.Font.system(size: 28, weight: .heavy, design: .rounded)
        static let title = SwiftUI.Font.system(size: 20, weight: .bold, design: .rounded)
        static let headline = SwiftUI.Font.system(size: 15, weight: .semibold, design: .rounded)
        static let body = SwiftUI.Font.system(size: 13, weight: .regular, design: .rounded)
        static let caption = SwiftUI.Font.system(size: 11, weight: .medium, design: .rounded)
        static let mono = SwiftUI.Font.system(size: 11.5, weight: .regular, design: .monospaced)
    }
}

/// Day / Night / Auto. Stored in UserDefaults under `janus.appearance` (DESIGN.md §5).
enum AppearanceMode: String, CaseIterable, Identifiable {
    case auto, day, night
    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .auto: "circle.lefthalf.filled"
        case .day: "sun.max.fill"
        case .night: "moon.stars.fill"
        }
    }

    var label: String {
        switch self {
        case .auto: "Auto"
        case .day: "Day"
        case .night: "Night"
        }
    }

    /// Applied app-wide through NSApp so sheets, menus and the title bar follow too.
    @MainActor func apply() {
        switch self {
        case .auto: NSApp.appearance = nil
        case .day: NSApp.appearance = NSAppearance(named: .aqua)
        case .night: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}

extension EnvironmentValues {
    /// True while SnapshotRenderer draws the window offscreen (debug only).
    @Entry var isSnapshot: Bool = false
}
