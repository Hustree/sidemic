import SwiftUI

/// The user's accent choice. Monochrome is the default.
enum AccentChoice: Equatable, Hashable {
    case preset(Preset)
    case custom(UInt32)

    enum Preset: String, CaseIterable {
        case monochrome, purple, blue, green, teal, orange, red, pink

        var name: String { rawValue.capitalized }

        /// Light and dark values. Monochrome follows the text colour.
        var values: (light: UInt32, dark: UInt32)? {
            switch self {
            case .monochrome: nil
            case .purple: (0x6B3FD4, 0xA98BFF)
            case .blue: (0x1F5FD0, 0x6EA2FF)
            case .green: (0x1E7A3C, 0x4ECB71)
            case .teal: (0x00707A, 0x3CC7D0)
            case .orange: (0xB35000, 0xFF9A3D)
            case .red: (0xC42B2B, 0xFF6B63)
            case .pink: (0xBE2C6A, 0xFF7AB2)
            }
        }
    }

    static let standard = AccentChoice.preset(.monochrome)

    var raw: String {
        switch self {
        case .preset(let preset): preset.rawValue
        case .custom(let hex): String(format: "custom:%06X", hex)
        }
    }

    init(raw: String?) {
        if let raw, let preset = Preset(rawValue: raw) {
            self = .preset(preset)
        } else if let raw, raw.hasPrefix("custom:"), let hex = UInt32(raw.dropFirst(7), radix: 16), hex <= 0xFFFFFF {
            self = .custom(hex)
        } else {
            self = .standard
        }
    }
}

/// Every colour token as numbers. See docs/DESIGN_SYSTEM.md.
struct Palette: Equatable {
    let primaryBackground, secondaryBackground, primaryText, secondaryText, separator: RGB
    /// Lit holes, the live tally and filled buttons: at least 3 to 1 on the background.
    let accent: RGB
    /// Links, at text sizes: at least 4.5 to 1.
    let accentText: RGB
    /// Label on an accent fill: at least 4.5 to 1.
    let onAccent: RGB
    /// Switch track, which has to show a white knob.
    let toggleTint: RGB

    init(accent choice: AccentChoice, isDark: Bool, increasedContrast: Bool) {
        primaryBackground = RGB(hex: isDark ? 0x141414 : 0xF4F4F2)
        secondaryBackground = RGB(hex: isDark ? 0x1F1F1F : 0xE9E9E6)
        primaryText = RGB(hex: isDark ? 0xF2F2F0 : 0x1A1A1A)
        secondaryText = increasedContrast ? primaryText : RGB(hex: isDark ? 0xA6A6A2 : 0x5C5C59)
        separator = increasedContrast ? RGB(hex: isDark ? 0x8A8A86 : 0x6E6E6A) : RGB(hex: isDark ? 0x333333 : 0xD2D2CE)

        let chosen: RGB? = switch choice {
        case .preset(let preset): preset.values.map { RGB(hex: isDark ? $0.dark : $0.light) }
        case .custom(let hex): RGB(hex: hex)
        }
        if let chosen {
            accent = chosen.readable(on: primaryBackground, minimum: increasedContrast ? 4.5 : 3)
            accentText = chosen.readable(on: primaryBackground, minimum: increasedContrast ? 7 : 4.5)
            onAccent = accent.labelColor
        } else {
            accent = primaryText
            accentText = primaryText
            onAccent = primaryBackground
        }
        toggleTint = accent.readable(on: .white, minimum: 3)
    }
}

/// The palette as SwiftUI colours, handed to views through the environment.
struct Theme {
    let primaryBackground, secondaryBackground, primaryText, secondaryText, separator: Color
    let accent, accentText, onAccent, toggleTint: Color
    let grilleHole: Color
    let grilleShutter: Color
    /// System colour, always shown with words and a symbol.
    let warning = Color.orange

    init(_ palette: Palette) {
        primaryBackground = Color(palette.primaryBackground)
        secondaryBackground = Color(palette.secondaryBackground)
        primaryText = Color(palette.primaryText)
        secondaryText = Color(palette.secondaryText)
        separator = Color(palette.separator)
        accent = Color(palette.accent)
        accentText = Color(palette.accentText)
        onAccent = Color(palette.onAccent)
        toggleTint = Color(palette.toggleTint)
        grilleHole = Color(palette.primaryText).opacity(0.13)
        grilleShutter = Color(palette.primaryText).opacity(0.4)
    }
}

extension Color {
    init(_ rgb: RGB) {
        self.init(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue)
    }

    /// The sRGB numbers of a colour from the system picker.
    var rgb: RGB {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(self).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return RGB(red: red, green: green, blue: blue)
    }
}

extension AccentChoice {
    /// The colour as it will be drawn, for the picker list.
    func swatch(isDark: Bool) -> Color {
        Color(Palette(accent: self, isDark: isDark, increasedContrast: false).accent)
    }

    /// Where the system colour picker starts.
    var pickerColor: Color {
        if case .custom(let hex) = self { return Color(RGB(hex: hex)) }
        return swatch(isDark: false)
    }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = Theme(Palette(accent: .standard, isDark: false, increasedContrast: false))
}

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

/// Builds the theme from the user's accent and the current appearance.
struct Themed: ViewModifier {
    let accent: AccentChoice

    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let theme = Theme(Palette(accent: accent, isDark: scheme == .dark, increasedContrast: contrast == .increased))
        content
            .environment(\.theme, theme)
            .tint(theme.accentText)
    }
}
