import Foundation

/// An sRGB colour as numbers, so contrast rules can be computed and tested.
struct RGB: Equatable {
    var red, green, blue: Double

    static let black = RGB(hex: 0x000000)
    static let white = RGB(hex: 0xFFFFFF)

    init(red: Double, green: Double, blue: Double) {
        self.red = min(max(red, 0), 1)
        self.green = min(max(green, 0), 1)
        self.blue = min(max(blue, 0), 1)
    }

    init(hex: UInt32) {
        self.init(
            red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    var hex: UInt32 {
        UInt32((red * 255).rounded()) << 16 | UInt32((green * 255).rounded()) << 8 | UInt32((blue * 255).rounded())
    }

    /// WCAG relative luminance.
    var luminance: Double {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    func contrast(with other: RGB) -> Double {
        let a = luminance, b = other.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    func mixed(with other: RGB, amount: Double) -> RGB {
        RGB(red: red + (other.red - red) * amount, green: green + (other.green - green) * amount,
            blue: blue + (other.blue - blue) * amount)
    }

    /// This colour, moved just far enough toward black or white to stand out from `background`.
    func readable(on background: RGB, minimum: Double) -> RGB {
        let target: RGB = RGB.black.contrast(with: background) > RGB.white.contrast(with: background)
            ? .black : .white
        for step in 0...50 {
            // Compare the value that will really be drawn, rounded to 8 bits.
            let candidate = RGB(hex: mixed(with: target, amount: Double(step) / 50).hex)
            if candidate.contrast(with: background) >= minimum { return candidate }
        }
        return target
    }

    /// Black or white, whichever reads better on this fill. One of them always reaches 4.5 to 1.
    var labelColor: RGB {
        contrast(with: .white) >= contrast(with: .black) ? .white : .black
    }
}
