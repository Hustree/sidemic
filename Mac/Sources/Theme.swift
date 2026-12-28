import SwiftUI

/// Colour tokens from docs/DESIGN_SYSTEM.md. The Mac panel is monochrome and follows the system appearance.
struct Theme {
    let primaryBackground: Color
    let primaryText: Color
    let secondaryText: Color
    let separator: Color
    let grilleHole: Color
    /// Lit holes. Monochrome on the Mac, so it is the text colour.
    var accent: Color { primaryText }

    /// A pairing code is always dark on white, so a camera can read it in Dark Mode too.
    static let codeBackground = Color.white

    init(_ scheme: ColorScheme, _ contrast: ColorSchemeContrast = .standard) {
        let dark = scheme == .dark, increased = contrast == .increased
        primaryBackground = Color(hex: dark ? 0x141414 : 0xF4F4F2)
        primaryText = Color(hex: dark ? 0xF2F2F0 : 0x1A1A1A)
        secondaryText = increased ? primaryText : Color(hex: dark ? 0xA6A6A2 : 0x5C5C59)
        separator = Color(hex: increased ? (dark ? 0x8A8A87 : 0x6E6E6B) : (dark ? 0x333333 : 0xD2D2CE))
        grilleHole = primaryText.opacity(increased ? 0.3 : 0.14)
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255)
    }
}
