import Foundation

enum AppLinks {
    /// Shown as text so it can be typed on the Mac.
    static let macApp = "https://joshua-bascos.vercel.app/sidemic"
    static let privacyPolicy = URL(string: "https://joshua-bascos.vercel.app/sidemic/privacy")
}

enum AppInfo {
    /// Set once, by APP_DISPLAY_NAME in project.yml.
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? ""
}
