import SwiftUI

/// Takes the big key's place when iOS access is off, since nothing else can work until it is on.
struct OpenSettingsKey: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button("Open Settings") {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        }
        .buttonStyle(KeyButtonStyle())
        .accessibilityShowsLargeContentViewer()
    }
}
