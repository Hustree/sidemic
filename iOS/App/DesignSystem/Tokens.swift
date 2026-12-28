import CoreGraphics

/// Space and shape. Colours live in Theme.swift.
enum Tokens {
    enum Space {
        static let hairline: CGFloat = 4
        static let small: CGFloat = 8
        static let compact: CGFloat = 12
        static let medium: CGFloat = 16
        static let large: CGFloat = 24
        static let extraLarge: CGFloat = 32
        static let huge: CGFloat = 48
        static let margin = large
    }

    enum Size {
        static let keyRadius: CGFloat = 14
        static let keyHeight: CGFloat = 88
        static let compactKeyHeight: CGFloat = 56
        static let minimumTarget: CGFloat = 44
        static let stateWord: CGFloat = 60
        static let wordmark: CGFloat = 292
        static let tallyWidth: CGFloat = 10
        static let grillePitch: CGFloat = 20
        static let grilleHole: CGFloat = 9
        static let grilleMinimumHeight: CGFloat = 160
        static let grillePreviewHeight: CGFloat = 120
        static let icon: CGFloat = 24
    }
}
