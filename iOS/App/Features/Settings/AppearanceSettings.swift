import Observation

/// The user's look: applied at once and remembered.
@MainActor
@Observable
final class AppearanceSettings {
    enum Interface: String, CaseIterable {
        case system, light, dark
        var name: String { rawValue.capitalized }
    }

    var interface: Interface {
        didSet {
            store.appearanceMode = interface.rawValue
            apply(interface)
        }
    }

    var accent: AccentChoice {
        didSet { store.accentColor = accent.raw }
    }

    @ObservationIgnored private let store: Preferences
    @ObservationIgnored private let apply: @MainActor (Interface) -> Void

    init(store: Preferences, apply: @escaping @MainActor (Interface) -> Void) {
        self.store = store
        self.apply = apply
        interface = store.appearanceMode.flatMap(Interface.init) ?? .system
        accent = AccentChoice(raw: store.accentColor)
    }

    /// Called once the window exists.
    func applyNow() { apply(interface) }

    func restoreDefault() {
        interface = .system
        accent = .standard
    }
}
