import SwiftUI

/// Tries the microphone without a Mac. Uses ink only: nothing leaves the phone.
/// Both the not-paired screen and first-launch setup use it, with their own words and actions.
struct MicCheckView<Actions: View>: View {
    let mic: MicViewModel
    let idleWord: String
    let idleDetail: String
    var deniedDetail: String?
    /// Set during setup, where the heading is a sentence and the bar holds Back.
    var step: OnboardingStep?
    var done: (() -> Void)?
    @ViewBuilder let actions: (_ isChecking: Bool) -> Actions

    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        GrillePage(mic: mic, showsBar: step != nil) {
            if let done {
                HStack {
                    Spacer()
                    Button("Done", action: done)
                        .font(.body.weight(.semibold))
                        .buttonStyle(.plain)
                        .frame(minWidth: Tokens.Size.minimumTarget, minHeight: Tokens.Size.minimumTarget,
                               alignment: .trailing)
                        .contentShape(Rectangle())
                        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                        .accessibilityShowsLargeContentViewer()
                }
            }
            if let step, mic.status == .off, mic.errorMessage == nil {
                OnboardingHeading(step, idleWord)
                Text(idleDetail).font(.subheadline).quiet().fixedSize(horizontal: false, vertical: true)
            } else {
                StatusHeader(status: mic.status, text: text, spokenName: "Nothing is being sent") {
                    if step == nil {
                        Text("To use this iPhone as a Mac microphone you need the free \(AppInfo.name) app on your Mac.")
                            .font(.footnote)
                            .quiet()
                    }
                }
            }
        } controls: {
            actions(mic.isChecking)
        }
        .onChange(of: scenePhase == .active, initial: true) { _, visible in
            mic.setMeterVisible(visible)
        }
        .onDisappear { if mic.isChecking { mic.stop() } }
    }

    private var text: StatusText {
        if mic.status == .off && mic.errorMessage == nil {
            return StatusText(word: idleWord, detail: idleDetail)
        }
        if mic.status == .microphoneDenied, let deniedDetail {
            var text = StatusText(status: .microphoneDenied, macName: "your Mac")
            text = StatusText(word: text.word, detail: deniedDetail, symbol: text.symbol)
            return text
        }
        return StatusText(status: mic.status, macName: "your Mac", errorMessage: mic.errorMessage)
    }
}

/// The mic check as reached from the not-paired screen.
struct StandaloneMicCheck: View {
    let mic: MicViewModel
    let done: () -> Void

    var body: some View {
        MicCheckView(
            mic: mic, idleWord: "Mic check",
            idleDetail: "Start, then speak. The grille shows your voice. Nothing is sent.", done: done
        ) { isChecking in
            if mic.status == .microphoneDenied {
                OpenSettingsKey()
            } else {
                Button {
                    Task { if mic.isChecking { mic.stop() } else { await mic.startCheck() } }
                } label: {
                    HStack(spacing: Tokens.Space.compact) {
                        DeskIcon(isChecking ? .stop : .mic)
                        Text(isChecking ? "Stop mic check" : "Start mic check")
                    }
                }
                .buttonStyle(KeyButtonStyle())
                .disabled(mic.isStarting)
            }
        }
    }
}
