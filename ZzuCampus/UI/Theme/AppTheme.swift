import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

struct ThemeColors {
    let primary: Color
    let secondary: Color
    let accentGlow: Color

    static let coursePalette: [Color] = [
        Color(hex: 0xA62138), // 郑大红
        Color(hex: 0x146B78), // 眉湖青
        Color(hex: 0x2A7A4B), // 荷园绿
        Color(hex: 0xC26A0A), // 银杏金
        Color(hex: 0x635199), // 图书馆紫
        Color(hex: 0x2158D6), // 科教蓝
    ]

    static let courseColorNames = ["郑大红", "眉湖青", "荷园绿", "银杏金", "图书馆紫", "科教蓝"]

    static func forPalette(_ palette: AppThemePalette, isDark: Bool) -> ThemeColors {
        switch palette {
        case .zzuCrimson:
            return ThemeColors(
                primary: isDark ? Color(hex: 0xFF7B89) : Color(hex: 0x9B1B30),
                secondary: isDark ? Color(hex: 0x8BD0DC) : Color(hex: 0x15616D),
                accentGlow: Color(hex: 0x9B1B30)
            )
        case .meihuTeal:
            return ThemeColors(
                primary: isDark ? Color(hex: 0x67D5E0) : Color(hex: 0x0F6B75),
                secondary: isDark ? Color(hex: 0xFFB2B9) : Color(hex: 0x9B1B30),
                accentGlow: Color(hex: 0x0F6B75)
            )
        case .ginkgoGold:
            return ThemeColors(
                primary: isDark ? Color(hex: 0xFFBA69) : Color(hex: 0xA65E00),
                secondary: isDark ? Color(hex: 0x8BD0DC) : Color(hex: 0x15616D),
                accentGlow: Color(hex: 0xC26A0A)
            )
        case .lotusSakura:
            return ThemeColors(
                primary: isDark ? Color(hex: 0xFF8EB6) : Color(hex: 0xB83B68),
                secondary: isDark ? Color(hex: 0xA2D9CE) : Color(hex: 0x2A7A4B),
                accentGlow: Color(hex: 0xB83B68)
            )
        case .libraryIndigo:
            return ThemeColors(
                primary: isDark ? Color(hex: 0x82A8FF) : Color(hex: 0x2952A3),
                secondary: isDark ? Color(hex: 0xFFBA69) : Color(hex: 0xA65E00),
                accentGlow: Color(hex: 0x2952A3)
            )
        }
    }
}

extension ThemeModeOption {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}
