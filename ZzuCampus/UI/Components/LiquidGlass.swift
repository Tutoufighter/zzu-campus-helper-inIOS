import SwiftUI

struct AmbientPageBackground<Content: View>: View {
    let palette: AppThemePalette
    @Environment(\.colorScheme) private var colorScheme
    @ViewBuilder let content: () -> Content

    var body: some View {
        let isDark = colorScheme == .dark
        let theme = ThemeColors.forPalette(palette, isDark: isDark)

        ZStack {
            (isDark ? Color.black : Color(hex: 0xF2F2F7))
                .ignoresSafeArea()

            // Subtle Apple ambient color wash
            RadialGradient(
                colors: [
                    theme.accentGlow.opacity(isDark ? 0.22 : 0.10),
                    Color.clear,
                ],
                center: .topTrailing,
                startRadius: 20,
                endRadius: 360
            )
            .ignoresSafeArea()

            RadialGradient(
                colors: [
                    theme.secondary.opacity(isDark ? 0.14 : 0.06),
                    Color.clear,
                ],
                center: .bottomLeading,
                startRadius: 10,
                endRadius: 320
            )
            .ignoresSafeArea()

            content()
        }
    }
}

struct LiquidGlassCard<Content: View>: View {
    var cornerRadius: CGFloat = 20
    var padding: CGFloat = 14
    @Environment(\.colorScheme) private var colorScheme
    @ViewBuilder let content: () -> Content

    var body: some View {
        let isDark = colorScheme == .dark
        content()
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(isDark ? Color.white.opacity(0.04) : Color.white.opacity(0.52))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: isDark
                                ? [Color.white.opacity(0.24), Color.white.opacity(0.06)]
                                : [Color.white.opacity(0.88), Color.black.opacity(0.06)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.8
                    )
            )
            .shadow(color: Color.black.opacity(isDark ? 0.35 : 0.06), radius: 12, x: 0, y: 6)
    }
}

struct GlassCircleButton: View {
    let systemName: String
    let tint: Color
    var accessibilityLabel: String = ""
    let action: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDark = colorScheme == .dark
        Button {
            AppleHaptics.light()
            action()
        } label: {
            Image(systemName: systemName)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 38, height: 38)
                .background(
                    Circle()
                        .fill(.ultraThinMaterial)
                        .overlay(Circle().fill(isDark ? Color.white.opacity(0.06) : Color.white.opacity(0.6)))
                )
                .overlay(
                    Circle()
                        .strokeBorder(Color.white.opacity(isDark ? 0.18 : 0.78), lineWidth: 0.7)
                )
                .shadow(color: Color.black.opacity(isDark ? 0.28 : 0.08), radius: 6, x: 0, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }
}
