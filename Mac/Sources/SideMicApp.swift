import SwiftUI

@main
struct SideMicApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarExtra {
            PanelView(model: delegate.model)
                .background(WindowVisibility { delegate.model.isPanelVisible = $0 })
        } label: {
            Image(systemName: delegate.model.state.menuSymbol)
                .accessibilityLabel(delegate.model.state.menuLabel)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel.live()
    private lazy var connectWindow = ConnectWindow(model: model)

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.start()
        // Until an iPhone has connected once, a menu bar icon alone is too easy to miss.
        if !model.hasConnected { connectWindow.show() }
    }

    /// Opening the app again from Finder shows something, since there is no Dock icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        connectWindow.show()
        return false
    }
}
