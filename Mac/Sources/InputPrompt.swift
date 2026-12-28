import SwiftUI

/// Asks before the Mac's microphone changes, or says that it did.
struct InputPromptView: View {
    let input: InputSwitcher
    let prompt: InputSwitcher.Prompt
    @State private var always = false

    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    private var theme: Theme { Theme(scheme, contrast) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch prompt {
            case .ask:
                heading("Use your iPhone as the microphone?")
                note("This Mac's sound input changes to \(AppName.display). Your current microphone comes back when you stop.")
                Toggle("Don't ask again", isOn: $always)
                    .tint(theme.accent)
                HStack {
                    Spacer()
                    Button("Not now") { input.decline() }.keyboardShortcut(.cancelAction)
                    Button("Switch") { input.accept(always: always) }.keyboardShortcut(.defaultAction)
                }
                .tint(theme.accent)
            case .switched:
                heading("Your iPhone is now the microphone")
                HStack(alignment: .firstTextBaseline) {
                    note("Your old one comes back when you stop.")
                    Spacer()
                    Button("Undo") { input.decline() }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(16)
        .frame(width: 340, alignment: .leading)
        .foregroundStyle(theme.primaryText)
        .background(theme.primaryBackground)
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.headline).accessibilityAddTraits(.isHeader)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(theme.secondaryText)
    }
}

/// The panel is not the key window when it appears, and one click must still press the button.
private final class FirstClickView: NSHostingView<InputPromptView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// A small panel at the top right. It never takes the keyboard from the app in use.
@MainActor
final class InputPromptPanel {
    private let input: InputSwitcher
    private var panel: NSPanel?

    init(input: InputSwitcher) { self.input = input }

    func show(_ prompt: InputSwitcher.Prompt?) {
        panel?.close()
        panel = nil
        guard let prompt, let screen = NSScreen.main else { return }
        let content = FirstClickView(rootView: InputPromptView(input: input, prompt: prompt))
        // The hidden title bar would otherwise add its height above the text.
        content.safeAreaRegions = []
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: content.fittingSize),
            styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.contentView = content
        panel.title = AppName.display
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let area = screen.visibleFrame
        panel.setFrameTopLeftPoint(NSPoint(x: area.maxX - panel.frame.width - 16, y: area.maxY - 16))
        panel.orderFrontRegardless()
        self.panel = panel
        NSAccessibility.post(
            element: panel, notification: .announcementRequested,
            userInfo: [
                .announcement: prompt == .ask
                    ? "Use your iPhone as the microphone?" : "Your iPhone is now the microphone",
                .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
}
