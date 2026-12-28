import Foundation
import Observation

enum PreferredName {
    static let limit = 40

    /// Trimmed, single spaced and short. Nil when nothing is left.
    static func clean(_ text: String) -> String? {
        let words = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let short = String(words.prefix(limit)).trimmingCharacters(in: .whitespaces)
        return short.isEmpty ? nil : short
    }
}

/// Holds the reducer's state and does what each change requires: saving, and releasing the mic.
@MainActor
@Observable
final class OnboardingViewModel {
    static let emptyNameMessage = "Enter a name, or tap Skip."

    private(set) var state: OnboardingState

    var nameText: String {
        // The text field writes the same value back when it takes focus, which must not hide the message.
        didSet { if nameText != oldValue { nameError = nil } }
    }
    private(set) var nameError: String?

    var step: OnboardingStep { state.step }
    var isReplay: Bool { state.mode == .replay }
    var storedName: String? { preferences.preferredName }

    /// Drives native navigation, so the back gesture just works.
    var path: [OnboardingStep] {
        get { state.path }
        set { send(.back(to: newValue.last ?? .welcome)) }
    }

    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let releaseMic: () -> Void
    @ObservationIgnored private let finished: (OnboardingState.Mode) -> Void

    init(mode: OnboardingState.Mode, preferences: Preferences, releaseMic: @escaping () -> Void,
         finished: @escaping (OnboardingState.Mode) -> Void) {
        self.preferences = preferences
        self.releaseMic = releaseMic
        self.finished = finished
        nameText = preferences.preferredName ?? ""
        state = .start(mode, savedStep: preferences.onboardingStep)
        saveStep()
    }

    func send(_ event: OnboardingEvent) {
        let old = state
        state = reduce(state, event)
        guard state != old else { return }
        if old.step == .mic && (state.step != .mic || state.isFinished) { releaseMic() }
        if state.isFinished {
            finished(state.mode)
        } else {
            saveStep()
        }
    }

    /// A replay leaves no trace, so quitting midway does not bring it back.
    private func saveStep() {
        guard state.mode == .firstRun else { return }
        preferences.onboardingStep = state.step.rawValue
    }

    func splashTapped() { send(.next(from: .splash)) }

    func getStarted() { send(.next(from: .welcome)) }

    func finish() { send(.finish) }

    func continueFromName() {
        guard let name = PreferredName.clean(nameText) else {
            nameError = Self.emptyNameMessage
            return
        }
        preferences.preferredName = name
        nameText = name
        send(.next(from: .name))
    }

    /// Keeps whatever name is already saved.
    func skipName() {
        nameError = nil
        send(.next(from: .name))
    }

    func continueFromAppearance() { send(.next(from: .appearance)) }

    /// Both Continue and Skip on the mic step.
    func leaveMic() { send(.next(from: .mic)) }
}
