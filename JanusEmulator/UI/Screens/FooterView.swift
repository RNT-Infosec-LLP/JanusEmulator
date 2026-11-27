import SwiftUI

/// "Crafted by RNT Infosec · v1.0.0" on every screen (DESIGN.md §8).
struct FooterView: View {
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }

    var body: some View {
        HStack(spacing: 8) {
            (Text("Crafted by ") + Text("RNT Infosec").fontWeight(.semibold))
            Circle()
                .fill(Janus.Palette.primaryGradient)
                .frame(width: 6, height: 6)
            Text("v\(version)")
        }
        .font(Janus.Font.caption)
        .tracking(1)
        .foregroundStyle(Janus.Palette.textSecondary)
        .frame(maxWidth: .infinity)
        .frame(height: 28)
        .accessibilityElement(children: .combine)
    }
}
