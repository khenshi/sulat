import SwiftUI

enum JournalTheme: String, CaseIterable, Identifiable {
    case warmPaper, sage, ocean, rose, graphite
    var id: Self { self }
    var title: String {
        switch self {
        case .warmPaper: "Warm Paper"
        case .sage: "Sage"
        case .ocean: "Ocean"
        case .rose: "Rose"
        case .graphite: "Graphite"
        }
    }

    func palette(dark: Bool) -> ThemePalette {
        switch (self, dark) {
        case (.warmPaper, false): ThemePalette(0xF8F5F0, 0xFFFFFF, 0x795548, 0xC5A88E, 0x29231F, 0x74685F, 0xDED5CB)
        case (.sage, false): ThemePalette(0xF2F5EF, 0xFFFFFF, 0x496348, 0xA8B99C, 0x222B22, 0x586858, 0xD5DED0)
        case (.ocean, false): ThemePalette(0xF0F5F8, 0xFFFFFF, 0x365E78, 0x9CBACB, 0x202C35, 0x536675, 0xD4E0E7)
        case (.rose, false): ThemePalette(0xFBF2F4, 0xFFFFFF, 0x875467, 0xD6A7B6, 0x35242B, 0x795D68, 0xE8D5DC)
        case (.graphite, false): ThemePalette(0xF4F4F5, 0xFFFFFF, 0x45454D, 0xA3A3AD, 0x242429, 0x64646D, 0xDADAE0)
        case (.warmPaper, true): ThemePalette(0x191613, 0x25211D, 0xC5A88E, 0xA68A72, 0xF3EDE5, 0xADA198, 0x3D352E, dark: true)
        case (.sage, true): ThemePalette(0x151C16, 0x202A21, 0xA8C49E, 0x819B78, 0xEAF2E8, 0xA5B4A2, 0x354538, dark: true)
        case (.ocean, true): ThemePalette(0x131C24, 0x1E2B36, 0x9CC7E0, 0x759EB8, 0xEAF3F9, 0xA4B7C6, 0x354654, dark: true)
        case (.rose, true): ThemePalette(0x21171C, 0x302129, 0xE0A9BC, 0xB78396, 0xF8EAF0, 0xC5A6B2, 0x49343E, dark: true)
        case (.graphite, true): ThemePalette(0x18181B, 0x252529, 0xC5C5CE, 0x9999A5, 0xF2F2F5, 0xB0B0BA, 0x3C3C43, dark: true)
        }
    }
}

struct ThemeColor {
    let hex: UInt32
    init(_ hex: UInt32) { self.hex = hex }
    var color: Color {
        Color(.sRGB, red: Double((hex >> 16) & 255) / 255,
              green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255, opacity: 1)
    }
}

struct ThemePalette {
    let background, surface, primary, accent, text, secondary, separator: ThemeColor
    let onPrimary: ThemeColor
    private let isDark: Bool
    // A focus/selection outline needs stronger contrast than a decorative separator.
    var focus: ThemeColor { primary }
    var disabled: ThemeColor { secondary }
    var destructive: ThemeColor { ThemeColor(isDark ? 0xFFB4AB : 0xA52A2A) }
    var chart: ThemeColor { primary }

    init(_ background: UInt32, _ surface: UInt32, _ primary: UInt32, _ accent: UInt32,
         _ text: UInt32, _ secondary: UInt32, _ separator: UInt32, dark: Bool = false) {
        isDark = dark
        self.background = ThemeColor(background)
        self.surface = ThemeColor(surface)
        self.primary = ThemeColor(primary)
        self.accent = ThemeColor(accent)
        self.text = ThemeColor(text)
        self.secondary = ThemeColor(secondary)
        self.separator = ThemeColor(separator)
        onPrimary = ThemeColor(dark ? 0x191613 : 0xFFFFFF)
    }
}

private struct PaletteKey: EnvironmentKey {
    static let defaultValue = JournalTheme.warmPaper.palette(dark: false)
}

extension EnvironmentValues {
    var journalPalette: ThemePalette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}

struct JournalAppearance: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let theme: JournalTheme
    func body(content: Content) -> some View {
        let palette = theme.palette(dark: colorScheme == .dark)
        content
            .environment(\.journalPalette, palette)
            .tint(palette.primary.color)
            .foregroundStyle(palette.text.color)
            .background(palette.background.color)
            .toolbarBackground(palette.background.color, for: .navigationBar, .tabBar)
            .toolbarBackground(.visible, for: .navigationBar, .tabBar)
    }
}
