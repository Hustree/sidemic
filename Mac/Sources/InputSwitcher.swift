import Foundation
import Observation

/// What happens to the Mac's microphone when the iPhone starts sending audio.
enum InputMode: String, CaseIterable {
    case ask, automatic, off

    var label: String {
        switch self {
        case .ask: "Ask to switch"
        case .automatic: "Switch automatically"
        case .off: "Do nothing"
        }
    }
}

/// Makes SideMic the Mac's microphone while the iPhone is sending audio, then puts the earlier one back.
/// A choice the user makes in between always wins.
@MainActor @Observable
final class InputSwitcher {
    enum Prompt: Equatable {
        /// Waiting for the user to say yes or no.
        case ask
        /// Says that the switch was made, for a few seconds.
        case switched
    }

    /// Whether apps that follow the system choice hear the iPhone right now.
    private(set) var isSelected = false
    private(set) var prompt: Prompt? {
        didSet { if prompt != oldValue { onPromptChange?(prompt) } }
    }
    var mode: InputMode {
        didSet {
            guard mode != oldValue else { return }
            defaults.set(mode.rawValue, forKey: Self.modeKey)
            log.write("When the iPhone connects: \(mode.label)")
            modeChanged()
        }
    }

    @ObservationIgnored var onPromptChange: ((Prompt?) -> Void)?
    @ObservationIgnored private let input: SystemInputControlling
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let log: EventLogging
    @ObservationIgnored private let restoreDelay: TimeInterval
    @ObservationIgnored private let noticeTime: TimeInterval
    @ObservationIgnored private var isPlaying = false
    /// The user has switched or said no. Lasts until the earlier microphone is back,
    /// so a short Wi-Fi drop neither asks again nor moves the input.
    @ObservationIgnored private var isSettled = false
    /// The earlier microphone was unplugged when it was time to go back to it.
    @ObservationIgnored private var isRestoreDue = false
    @ObservationIgnored private var restoreTimer: Timer?
    @ObservationIgnored private var noticeTimer: Timer?

    private static let uid = CoreAudioOutput.deviceUID
    private static let modeKey = "inputMode"
    /// Saved, so a crash or a power cut does not leave the Mac on a silent microphone.
    private static let previousKey = "previousInputUID"

    init(
        input: SystemInputControlling, defaults: UserDefaults, log: EventLogging,
        restoreDelay: TimeInterval = 5, noticeTime: TimeInterval = 6
    ) {
        self.input = input
        self.defaults = defaults
        self.log = log
        self.restoreDelay = restoreDelay
        self.noticeTime = noticeTime
        mode = defaults.string(forKey: Self.modeKey).flatMap(InputMode.init) ?? .ask
    }

    func start() {
        input.onChange = { [weak self] in
            MainActor.assumeIsolated { self?.inputChanged() }
        }
        restorePrevious()
        refresh()
    }

    func update(isPlaying: Bool) {
        guard isPlaying != self.isPlaying else { return }
        self.isPlaying = isPlaying
        if isPlaying {
            isRestoreDue = false
            restoreTimer?.invalidate()
            restoreTimer = nil
            begin()
        } else {
            prompt = nil
            restoreTimer = after(restoreDelay) { $0.finish() }
        }
    }

    /// Yes in the prompt.
    func accept(always: Bool) {
        if always { mode = .automatic }
        prompt = nil
        // Saying "always" has already switched.
        if !isSettled { switchInput() }
    }

    /// No in the prompt, or Undo after an automatic switch.
    func decline() {
        prompt = nil
        isSettled = true
        restorePrevious()
    }

    /// Puts the earlier microphone back now. Also called when the app quits.
    func finish() {
        restoreTimer?.invalidate()
        restoreTimer = nil
        prompt = nil
        isSettled = false
        restorePrevious()
    }

    private func begin() {
        guard !isSettled, !isSelected else { return }
        switch mode {
        case .off: break
        case .ask: prompt = .ask
        case .automatic:
            switchInput()
            guard isSelected else { return }
            prompt = .switched
            noticeTimer?.invalidate()
            noticeTimer = after(noticeTime) { if $0.prompt == .switched { $0.prompt = nil } }
        }
    }

    private func modeChanged() {
        switch mode {
        case .off:
            prompt = nil
            isSettled = false
            restorePrevious()
        case .ask: break
        case .automatic:
            prompt = nil
            if isPlaying, !isSelected { switchInput() }
        }
    }

    private func switchInput() {
        isSettled = true
        guard let previous = input.current, previous != Self.uid else { return }
        defaults.set(previous, forKey: Self.previousKey)
        if input.select(Self.uid) {
            log.write("Mac input: switched to SideMic")
        } else {
            defaults.removeObject(forKey: Self.previousKey)
            log.write("Mac input: could not switch to SideMic")
        }
        refresh()
    }

    private func restorePrevious() {
        guard let previous = defaults.string(forKey: Self.previousKey) else { return }
        let wasDue = isRestoreDue
        isRestoreDue = false
        if input.current != Self.uid {
            defaults.removeObject(forKey: Self.previousKey)
            log.write("Mac input: left as chosen by the user")
        } else if input.select(previous) {
            defaults.removeObject(forKey: Self.previousKey)
            log.write("Mac input: back to the earlier microphone")
        } else {
            isRestoreDue = true
            if !wasDue { log.write("Mac input: the earlier microphone is not connected") }
        }
        refresh()
    }

    private func inputChanged() {
        if isRestoreDue { restorePrevious() }
        refresh()
    }

    private func refresh() {
        let new = input.current == Self.uid
        if new != isSelected { isSelected = new }
        // Chosen by hand in System Settings while the question was open, or changed away during the note.
        if new, prompt == .ask { prompt = nil }
        if !new, prompt == .switched { prompt = nil }
    }

    /// The common run loop modes keep the timer going while a menu is open.
    private func after(_ delay: TimeInterval, _ work: @escaping @MainActor @Sendable (InputSwitcher) -> Void) -> Timer {
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { if let self { work(self) } }
        }
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }
}
