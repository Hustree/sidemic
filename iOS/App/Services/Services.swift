import Foundation
import MicKit

enum CaptureEvent: Equatable {
    /// Something else took the microphone. Capture comes back by itself when it can.
    case interrupted
    case resumed
}

protocol AudioCapturing: AnyObject {
    /// Called off the main thread.
    var onBlock: ((CapturedBlock) -> Void)? { get set }
    var onEvent: ((CaptureEvent) -> Void)? { get set }
    func start() async throws
    func stop()
    /// Tries again after an interruption that never reported its end.
    func resumeIfNeeded()
}

protocol StreamingClient: AnyObject {
    var onStateChange: ((MicClient.State) -> Void)? { get set }
    var onProblemChange: ((MicClient.Problem?) -> Void)? { get set }
    func start()
    func stop()
    func send(_ packet: AudioPacket)
}

extension MicClient: StreamingClient {}

protocol PairingStoring {
    /// Nil when nothing is saved. Throws when the Keychain refuses to say.
    func read() throws -> Pairing?
    @discardableResult func save(_ pairing: Pairing) -> Bool
    func delete()
}

extension PairingStore: PairingStoring {}

enum PermissionState { case undetermined, denied, granted }

protocol MicPermission {
    var state: PermissionState { get }
    func request() async -> Bool
}

/// Everything kept in UserDefaults.
protocol Preferences: AnyObject {
    var keepScreenAwake: Bool { get set }
    var preferredName: String? { get set }
    var appearanceMode: String? { get set }
    var accentColor: String? { get set }
    var onboardingStep: String? { get set }
    var onboardingCompletedAt: Date? { get set }
    var onboardingVersion: Int? { get set }
}

protocol ScreenWaking {
    @MainActor func setKeepAwake(_ on: Bool)
}
