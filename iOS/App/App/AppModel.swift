import Foundation
import MicKit
import Observation

/// Pairing lives here: which Mac is trusted, and links waiting for the user to confirm.
@MainActor
@Observable
final class AppModel {
    enum PairingProblem: Equatable { case invalidLink, saveFailed }
    enum ScanState: Equatable { case starting, scanning, wrongCode, denied, unavailable }

    let mic: MicViewModel
    private(set) var pairing: Pairing?
    /// The Keychain refused to say whether there is a pairing, so nothing may be assumed or replaced.
    private(set) var isPairingUnreadable = false
    private(set) var onboarding: OnboardingViewModel?
    private(set) var preferredName: String?
    private(set) var pendingPairing: Pairing?
    private(set) var problem: PairingProblem?
    /// The waiting pairing came in as a link, not from the scanner in the app.
    private(set) var isPendingFromLink = false
    var isShowingSettings = false
    private(set) var isShowingMicCheck = false
    /// Nil while the scanner is closed.
    private(set) var scan: ScanState?
    let appearance: AppearanceSettings

    @ObservationIgnored private let store: PairingStoring
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let camera: CodeCamera
    @ObservationIgnored private let now: () -> Date

    init(store: PairingStoring, mic: MicViewModel, appearance: AppearanceSettings,
         preferences: Preferences, camera: CodeCamera, now: @escaping () -> Date = Date.init) {
        self.store = store
        self.mic = mic
        self.appearance = appearance
        self.preferences = preferences
        self.camera = camera
        self.now = now
        preferredName = preferences.preferredName
        readPairing()
        if !isPairingUnreadable, pairing == nil, preferences.onboardingCompletedAt == nil {
            onboarding = makeOnboarding(.firstRun)
        }
    }

    /// The quiet line on the main screen. Only while the mic is off and nothing is wrong.
    var greeting: String? {
        guard mic.status == .off, mic.errorMessage == nil else { return nil }
        return Greeting.text(name: preferredName, hour: Calendar.current.component(.hour, from: now()))
    }

    func setName(_ text: String) {
        preferredName = PreferredName.clean(text)
        preferences.preferredName = preferredName
    }

    /// Keeps the pairing and every preference.
    func replayOnboarding() {
        isShowingSettings = false
        mic.stop()
        onboarding = makeOnboarding(.replay)
    }

    /// Also the retry after the Keychain refused.
    func readPairing() {
        do {
            pairing = try store.read()
            isPairingUnreadable = false
            mic.use(pairing)
        } catch {
            isPairingUnreadable = true
        }
    }

    func becameActive() {
        if isPairingUnreadable { readPairing() }
        mic.becameActive()
    }

    private func makeOnboarding(_ mode: OnboardingState.Mode) -> OnboardingViewModel {
        OnboardingViewModel(
            mode: mode, preferences: preferences,
            releaseMic: { [mic] in if mic.isChecking || mic.isStarting { mic.stop() } },
            finished: { [weak self] in self?.onboardingFinished($0) })
    }

    private func onboardingFinished(_ mode: OnboardingState.Mode) {
        if mic.isChecking { mic.stop() }
        if mode == .firstRun {
            preferences.onboardingCompletedAt = now()
            preferences.onboardingVersion = OnboardingState.version
            preferences.onboardingStep = nil
        }
        preferredName = preferences.preferredName
        onboarding = nil
    }

    func openMicCheck() { isShowingMicCheck = true }

    func closeMicCheck() {
        if pairing == nil { mic.stop() }
        isShowingMicCheck = false
    }

    /// The camera is asked for here and nowhere else.
    func openScanner() async {
        guard scan == nil else { return }
        isShowingSettings = false
        guard camera.isSupported else {
            scan = .unavailable
            return
        }
        scan = .starting
        var isAllowed = camera.state == .granted
        if camera.state == .undetermined { isAllowed = await camera.request() }
        // The scanner may have been closed while iOS was asking.
        guard scan == .starting else { return }
        scan = isAllowed ? .scanning : .denied
    }

    func closeScanner() { scan = nil }

    func scannerFailed() {
        if scan != nil { scan = .unavailable }
    }

    /// Choosing to scan is the consent to pair. Only replacing another Mac is asked about again.
    func scanned(_ text: String) {
        guard scan == .scanning || scan == .wrongCode else { return }
        guard let new = URL(string: text).flatMap(Pairing.init(url:)) else {
            scan = .wrongCode
            return
        }
        scan = nil
        guard !new.isSameMac(as: pairing) else { return }
        pendingPairing = new
        isPendingFromLink = false
        if pairing == nil { confirmPairing() }
    }

    func handle(_ url: URL) {
        scan = nil
        if isShowingMicCheck { closeMicCheck() }
        guard let new = Pairing(url: url) else {
            // The error screen covers Mute and Stop.
            mic.stop()
            isShowingSettings = false
            problem = .invalidLink
            return
        }
        problem = nil
        if mic.isChecking { mic.stop() }
        if isPairingUnreadable { readPairing() }
        guard !isPairingUnreadable else { return }
        guard !new.isSameMac(as: pairing) else { return }
        // So does the confirm screen.
        mic.stop()
        isShowingSettings = false
        pendingPairing = new
        isPendingFromLink = true
    }

    func confirmPairing() {
        guard let new = pendingPairing else { return }
        pendingPairing = nil
        mic.stop()
        guard store.save(new) else {
            // Saving replaces the old entry, so reload to show what is really stored.
            readPairing()
            problem = .saveFailed
            return
        }
        pairing = new
        mic.use(new)
        onboarding?.finish()
    }

    func cancelPairing() { pendingPairing = nil }

    func dismissProblem() { problem = nil }

    func unpair() {
        isShowingSettings = false
        mic.use(nil)
        store.delete()
        pairing = nil
    }
}
