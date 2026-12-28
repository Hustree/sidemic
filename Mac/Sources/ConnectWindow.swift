import SwiftUI

/// The first thing people see: a code big enough to scan from where they sit.
struct ConnectView: View {
    let model: AppModel
    let done: () -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    private var theme: Theme { Theme(scheme, contrast) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if model.isConnected {
                heading("Connected")
                Text(model.microphoneNote)
                note("\(AppName.display) stays in the menu bar at the top of your screen.")
                HStack {
                    Spacer()
                    Button("Done", action: done).keyboardShortcut(.cancelAction)
                }
            } else if model.hasConnected && !model.isCodeRequested {
                heading("Waiting")
                Text("Open \(AppName.display) on your iPhone and start the microphone. Both must be on the same Wi-Fi.")
                attention
                HStack {
                    Button("Show pairing code") { model.isCodeRequested = true }
                    Spacer()
                    Button("Done", action: done).keyboardShortcut(.cancelAction)
                }
            } else {
                heading("Scan to connect")
                Text("Open \(AppName.display) on your iPhone, tap Scan to connect and point it at this code.")
                PairingCode(url: model.pairing.url, side: 288)
                note("Then start the mic on your iPhone. Keep both on the same Wi-Fi.")
                attention
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
        .frame(width: 360, alignment: .leading)
        .foregroundStyle(theme.primaryText)
        .background(theme.primaryBackground)
    }

    @ViewBuilder private var attention: some View {
        if model.state.needsAttention {
            Label("Click \(AppName.display) in the menu bar to fix a problem.",
                  systemImage: "exclamationmark.triangle.fill")
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(.system(.largeTitle, weight: .heavy).width(.expanded))
            .accessibilityAddTraits(.isHeader)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(theme.secondaryText)
    }
}

@MainActor
final class ConnectWindow {
    private let model: AppModel
    private var window: NSWindow?

    init(model: AppModel) { self.model = model }

    func show() {
        let window = window ?? make()
        self.window = window
        model.isCodeRequested = false
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func make() -> NSWindow {
        let content = NSHostingController(rootView: ConnectView(model: model) { [weak self] in self?.window?.close() })
        content.sizingOptions = .preferredContentSize
        let window = NSWindow(contentViewController: content)
        window.title = AppName.display
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }
}
