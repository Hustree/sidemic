import XCTest
@testable import SideMic

final class ThemeTests: XCTestCase {
    private var choices: [AccentChoice] {
        // Every preset, then custom colours that are hard to read somewhere.
        AccentChoice.Preset.allCases.map(AccentChoice.preset)
            + [0xFFF3A0, 0x0A0A0A, 0xFAFAFA, 0x808080, 0xF4F4F2, 0x141414].map { AccentChoice.custom($0) }
    }

    func testEveryAccentIsReadableInBothAppearances() {
        for choice in choices {
            for isDark in [false, true] {
                for increased in [false, true] {
                    let p = Palette(accent: choice, isDark: isDark, increasedContrast: increased)
                    let note = "\(choice.raw) dark=\(isDark) increased=\(increased)"
                    XCTAssertGreaterThanOrEqual(
                        p.accent.contrast(with: p.primaryBackground), increased ? 4.5 : 3, note)
                    XCTAssertGreaterThanOrEqual(p.accentText.contrast(with: p.primaryBackground), 4.5, note)
                    XCTAssertGreaterThanOrEqual(p.onAccent.contrast(with: p.accent), 4.5, note)
                    XCTAssertGreaterThanOrEqual(p.toggleTint.contrast(with: .white), 3, note)
                }
            }
        }
    }

    func testTextTokensMeetAA() {
        for isDark in [false, true] {
            let p = Palette(accent: .standard, isDark: isDark, increasedContrast: false)
            for background in [p.primaryBackground, p.secondaryBackground] {
                XCTAssertGreaterThanOrEqual(p.primaryText.contrast(with: background), 4.5)
                XCTAssertGreaterThanOrEqual(p.secondaryText.contrast(with: background), 4.5)
            }
        }
    }

    func testDefaultIsMonochrome() {
        let light = Palette(accent: .standard, isDark: false, increasedContrast: false)
        XCTAssertEqual(light.accent, light.primaryText)
        XCTAssertEqual(light.onAccent, light.primaryBackground)
    }

    func testReadableColoursAreLeftAlone() {
        let p = Palette(accent: .custom(0x1F5FD0), isDark: false, increasedContrast: false)
        XCTAssertEqual(p.accent.hex, 0x1F5FD0)
        XCTAssertEqual(p.onAccent, .white)
    }

    func testLabelColourFollowsTheFill() {
        XCTAssertEqual(RGB(hex: 0xFFF3A0).labelColor, .black)
        XCTAssertEqual(RGB(hex: 0x10204A).labelColor, .white)
    }

    func testAccentSurvivesStorageAndBadValuesFallBack() {
        for choice in choices { XCTAssertEqual(AccentChoice(raw: choice.raw), choice) }
        for bad in [nil, "", "gold", "custom:zz", "custom:1234567"] {
            XCTAssertEqual(AccentChoice(raw: bad), .standard)
        }
    }

    @MainActor
    func testAppearanceAppliesAtOncePersistsAndRestores() {
        let store = FakePreferences()
        var applied: [AppearanceSettings.Interface] = []
        let settings = AppearanceSettings(store: store, apply: { applied.append($0) })
        XCTAssertEqual(settings.accent, .standard)
        settings.interface = .dark
        settings.accent = .preset(.teal)
        XCTAssertEqual(applied, [.dark])
        let reloaded = AppearanceSettings(store: store, apply: { _ in })
        XCTAssertEqual(reloaded.interface, .dark)
        XCTAssertEqual(reloaded.accent, .preset(.teal))
        settings.restoreDefault()
        XCTAssertEqual(applied, [.dark, .system])
        XCTAssertEqual(store.accentColor, "monochrome")
    }
}
