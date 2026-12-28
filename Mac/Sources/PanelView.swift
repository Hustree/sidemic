import SwiftUI

struct PanelView: View {
    let model: AppModel
    /// Fixed level for rendering images; nil reads the real one.
    var previewLevel: Double?

    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var theme: Theme { Theme(scheme, contrast) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            content
            if model.keychainFailed {
                note("\(AppName.display) could not use your Keychain for the pairing. Quit and open it again, or scan the code with your iPhone.")
            }
            theme.separator
                .frame(height: 1)
                .accessibilityHidden(true)
            inputChoice
            footer
        }
        .padding(16)
        .frame(width: 280, alignment: .leading)
        .foregroundStyle(theme.primaryText)
        .background(theme.primaryBackground)
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .notPaired:
            Text("Scan to connect")
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            code
            note("Open \(AppName.display) on your iPhone and tap Scan to connect. Keep both on the same Wi-Fi.")
        case .waiting:
            stateWord("Waiting", tally: .off)
            Text("Open \(AppName.display) on your iPhone and start the microphone. Both must be on the same Wi-Fi.")
                .fixedSize(horizontal: false, vertical: true)
            // Smaller than on first pairing: here the next step is the sentence above, not the code.
            note("New iPhone? Tap Scan to connect in its \(AppName.display) app.")
            PairingCode(url: model.pairing.url, side: 132)
        case .live, .muted:
            let muted = model.state == .muted
            stateWord(muted ? "Muted" : "Live", tally: muted ? .hollow : .solid)
            meter(muted: muted)
            note(muted
                ? "Your call hears silence. Unmute on your iPhone."
                : model.microphoneNote)
            requestedCode
        case .driverMissing:
            problem(
                "Audio driver missing",
                "Run the \(AppName.display) installer again. Until then, call apps cannot hear your iPhone.")
            requestedCode
        case .outputFailed(let detail):
            problem(
                "Cannot play audio",
                "Quit \(AppName.display) and open it again. If this stays, restart your Mac.", detail: detail)
            requestedCode
        case .listenerError(let detail):
            problem(
                "Your iPhone cannot find this Mac",
                "Turn on Wi-Fi. Then open System Settings, Privacy & Security, Local Network and allow \(AppName.display).",
                detail: detail)
            requestedCode
        }
    }

    private var code: some View {
        PairingCode(url: model.pairing.url)
    }

    @ViewBuilder private var requestedCode: some View {
        if model.isCodeRequested {
            code
            Button("Hide code") { model.isCodeRequested = false }
        } else {
            Button("Scan to connect another iPhone") { model.isCodeRequested = true }
        }
    }

    private enum Tally { case solid, hollow, off }

    /// The state reads by word and shape: a solid bar when live, an outline when muted, none otherwise.
    private func stateWord(_ word: String, tally: Tally) -> some View {
        HStack(spacing: 12) {
            if tally != .off {
                Rectangle()
                    .strokeBorder(theme.primaryText, lineWidth: tally == .hollow ? 2 : 5)
                    .frame(width: 10, height: 30)
                    .accessibilityHidden(true)
            }
            Text(word).font(.system(.largeTitle, weight: .heavy).width(.expanded))
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// Draws only while the panel is open, and only while there is something to show.
    private func meter(muted: Bool) -> some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: muted || !model.isPanelVisible)) { _ in
            Grille(
                level: muted ? 0 : previewLevel ?? model.level,
                lit: theme.accent, unlit: theme.grilleHole, reduceMotion: reduceMotion)
        }
        .frame(height: 56)
    }

    @ViewBuilder private func problem(_ title: String, _ next: String, detail: String? = nil) -> some View {
        Label(title, systemImage: "exclamationmark.triangle.fill")
            .font(.headline)
            .accessibilityAddTraits(.isHeader)
        Text(next).fixedSize(horizontal: false, vertical: true)
        if let detail {
            note("Details: \(detail)")
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var inputChoice: some View {
        @Bindable var input = model.input
        return VStack(alignment: .leading, spacing: 4) {
            note("When your iPhone connects")
            Picker("When your iPhone connects", selection: $input.mode) {
                ForEach(InputMode.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .labelsHidden()
        }
    }

    @ViewBuilder private var footer: some View {
        if model.isConfirmingReset {
            Text("Reset pairing? Your iPhone is disconnected and has to scan again.")
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel") { model.isConfirmingReset = false }
                    .keyboardShortcut(.cancelAction)
                Button("Reset", role: .destructive) { model.resetPairing() }
                    .accessibilityLabel("Reset pairing")
            }
        } else {
            note(model.pairing.macName)
            HStack {
                Button("Reset pairing…") { model.isConfirmingReset = true }
                Spacer()
                Button("Show log") { model.showLog() }
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
                    .keyboardShortcut("q")
                    .accessibilityLabel("Quit \(AppName.display)")
            }
            // Quieter than the actions that belong to the current state.
            .buttonStyle(.borderless)
        }
    }
}
