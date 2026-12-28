#if DEBUG
import Foundation
import MicKit

/// Debug builds only: `-demo <state>` shows one state with stand-in services, for screenshots and review.
/// Nothing here records, pairs or touches the network.
enum Demo: String, CaseIterable {
    case notPaired, confirm, replace, badLink, saveFailed, off, startFailed, starting, searching, live, muted,
         lost, interrupted, micDenied, networkDenied, noWifi, settings, appearance, micCheckOff, micCheck,
         timedOut, greeting, unreadable, setupWelcome, setupName, setupNameError, setupAppearance, setupMic,
         setupMicTesting, setupMicDenied, setupReady, setupReadyNoName, splash, replayAlert, replayWelcome,
         replayReady, scan, scanWrongCode, scanDenied, scanUnavailable, scanReplace

    /// `-splashTime 0.4` holds the splash at that moment.
    static let splashTime = UserDefaults.standard.object(forKey: "splashTime")
        .flatMap { Double("\($0)") }

    /// `-splashName Micio` tries the splash with another name.
    static let splashName = UserDefaults.standard.string(forKey: "splashName")

    static let requested = UserDefaults.standard.string(forKey: "demo").flatMap(Demo.init)

    private static let studio = Pairing.generate(macName: "Studio Mac")
    private static let laptop = Pairing.generate(macName: "Travel Laptop")

    @MainActor
    func makeModel() -> AppModel {
        let paired: Pairing? = switch self {
        case .notPaired, .confirm, .saveFailed, .micCheck, .micCheckOff,
             .scan, .scanWrongCode, .scanDenied, .scanUnavailable: nil
        case _ where setupStep != nil: nil
        default: Demo.studio
        }
        let preferences = MemoryPreferences()
        preferences.accentColor = UserDefaults.standard.string(forKey: "demoAccent")
        preferences.appearanceMode = UserDefaults.standard.string(forKey: "demoInterface")
        preferences.preferredName = self == .setupReadyNoName ? nil : "Joshua"
        if let setupStep {
            // A saved splash resumes at the welcome, so leave it unsaved to show the splash.
            preferences.onboardingStep = setupStep == .splash ? nil : setupStep.rawValue
            if self == .setupName || self == .setupNameError { preferences.preferredName = nil }
        } else {
            preferences.onboardingCompletedAt = Date()
        }
        return AppModel(
            store: Store(pairing: paired, failsToSave: self == .saveFailed, isLocked: self == .unreadable),
            mic: MicViewModel(
                capture: Capture(demo: self), makeClient: { [self] _ in Client(demo: self) },
                permission: Permission(demo: self), preferences: preferences, screen: Screen(),
                unreachableTimeout: .milliseconds(500)),
            appearance: AppearanceSettings(store: preferences, apply: WindowStyle.apply),
            preferences: preferences,
            camera: Camera(demo: self))
    }

    private var setupStep: OnboardingStep? {
        switch self {
        case .splash: .splash
        case .setupWelcome: .welcome
        case .setupName, .setupNameError: .name
        case .setupAppearance: .appearance
        case .setupMic, .setupMicTesting, .setupMicDenied: .mic
        case .setupReady, .setupReadyNoName: .ready
        default: nil
        }
    }

    @MainActor
    func play(on model: AppModel) async {
        switch self {
        case .confirm: model.handle(Demo.studio.url)
        case .replace: model.handle(Demo.laptop.url)
        case .badLink: model.handle(URL(string: "sidemic://pair")!)
        case .saveFailed:
            model.handle(Demo.studio.url)
            model.confirmPairing()
        case .settings, .appearance: model.isShowingSettings = true
        case .micCheckOff: model.openMicCheck()
        case .micCheck:
            model.openMicCheck()
            await model.mic.startCheck()
        case .timedOut:
            await model.mic.start()
            // Waits until the scene has finished becoming active, which would cancel the clock.
            try? await Task.sleep(for: .seconds(1))
            model.mic.enteredBackground()
        case .notPaired, .off, .micDenied, .greeting, .unreadable: break
        case .replayAlert:
            await model.mic.start()
            model.isShowingSettings = true
        case .replayWelcome:
            model.replayOnboarding()
            model.onboarding?.splashTapped()
        case .replayReady:
            model.replayOnboarding()
            for step in OnboardingStep.allCases.dropLast() { model.onboarding?.send(.next(from: step)) }
        case .splash: break
        case .scan, .scanDenied, .scanUnavailable, .scanReplace: await model.openScanner()
        case .scanWrongCode:
            await model.openScanner()
            model.scanned("https://example.com")
        case .setupNameError: model.onboarding?.continueFromName()
        case .setupMicTesting, .setupMicDenied: await model.mic.startCheck()
        case .setupWelcome, .setupName, .setupAppearance, .setupMic, .setupReady, .setupReadyNoName: break
        default:
            await model.mic.start()
            if self == .muted { model.mic.toggleMute() }
        }
    }

    private final class Capture: AudioCapturing, @unchecked Sendable {
        var onBlock: ((CapturedBlock) -> Void)?
        var onEvent: ((CaptureEvent) -> Void)?
        private let demo: Demo
        private var timer: Timer?

        init(demo: Demo) { self.demo = demo }

        func start() async throws {
            if demo == .startFailed { throw CaptureError() }
            if demo == .starting { try await Task.sleep(for: .seconds(3600)) }
            await MainActor.run {
                timer = Timer.scheduledTimer(withTimeInterval: 0.01, repeats: true) { [weak self] _ in
                    self?.onBlock?(CapturedBlock(sampleRate: 48_000, samples: [0], level: 0.62))
                }
                if demo == .interrupted {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                        self?.onEvent?(.interrupted)
                    }
                }
            }
        }

        func stop() {
            timer?.invalidate()
            timer = nil
        }

        func resumeIfNeeded() {}
    }

    private final class Client: StreamingClient {
        var onStateChange: ((MicClient.State) -> Void)?
        var onProblemChange: ((MicClient.Problem?) -> Void)?
        private let demo: Demo

        init(demo: Demo) { self.demo = demo }

        func start() {
            switch demo {
            case .live, .muted, .interrupted:
                onStateChange?(.connected)
            case .lost:
                onStateChange?(.connected)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                    self?.onStateChange?(.searching)
                }
            case .networkDenied:
                onProblemChange?(.localNetworkDenied)
            case .noWifi:
                onProblemChange?(.noLocalNetwork)
            default:
                break
            }
        }

        func stop() {}
        func send(_ packet: AudioPacket) {}
    }

    private struct Permission: MicPermission {
        let demo: Demo
        var state: PermissionState { demo == .micDenied || demo == .setupMicDenied ? .denied : .granted }
        func request() async -> Bool { state == .granted }
    }

    private struct Camera: CodeCamera {
        let demo: Demo
        var isSupported: Bool { demo != .scanUnavailable }
        var state: PermissionState { demo == .scanDenied ? .denied : .granted }
        func request() async -> Bool { state == .granted }
    }

    private final class Store: PairingStoring {
        private var pairing: Pairing?
        private let failsToSave: Bool
        private let isLocked: Bool
        private struct Locked: Error {}

        init(pairing: Pairing?, failsToSave: Bool, isLocked: Bool) {
            self.isLocked = isLocked
            self.pairing = pairing
            self.failsToSave = failsToSave
        }

        func read() throws -> Pairing? {
            if isLocked { throw Locked() }
            return pairing
        }
        func save(_ new: Pairing) -> Bool {
            if !failsToSave { pairing = new }
            return !failsToSave
        }
        func delete() { pairing = nil }
    }

    private final class MemoryPreferences: Preferences {
        var keepScreenAwake = false
        var preferredName: String?
        var appearanceMode: String?
        var accentColor: String?
        var onboardingStep: String?
        var onboardingCompletedAt: Date?
        var onboardingVersion: Int?
    }
    private struct Screen: ScreenWaking { func setKeepAwake(_ on: Bool) {} }
}
#endif
