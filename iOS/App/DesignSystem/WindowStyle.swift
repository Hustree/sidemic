import UIKit

/// Forcing light or dark on the window covers sheets and alerts too, and undoes cleanly.
enum WindowStyle {
    @MainActor
    static func apply(_ interface: AppearanceSettings.Interface) {
        let style: UIUserInterfaceStyle = switch interface {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            scene.windows.forEach { $0.overrideUserInterfaceStyle = style }
        }
    }
}
