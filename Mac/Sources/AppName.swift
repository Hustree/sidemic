import Foundation

enum AppName {
    /// The name people see, from the SIDEMIC_DISPLAY_NAME build setting. The audio device has the same one.
    static let display = Bundle(for: Token.self).object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? ""

    private final class Token {}
}
