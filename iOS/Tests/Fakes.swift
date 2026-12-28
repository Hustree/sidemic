import Foundation
import MicKit
import XCTest
@testable import SideMic

final class FakeCapture: AudioCapturing {
    var onBlock: ((CapturedBlock) -> Void)?
    var onEvent: ((CaptureEvent) -> Void)?
    var startError: Error?
    private(set) var startCount = 0
    private(set) var isRunning = false
    private(set) var resumeCount = 0

    func start() async throws {
        startCount += 1
        if let startError { throw startError }
        isRunning = true
    }

    func stop() { isRunning = false }
    func resumeIfNeeded() { resumeCount += 1 }
}

final class FakeClient: StreamingClient {
    var onStateChange: ((MicClient.State) -> Void)?
    var onProblemChange: ((MicClient.Problem?) -> Void)?
    private(set) var isStarted = false
    private(set) var sent: [AudioPacket] = []

    func start() { isStarted = true }
    func stop() { isStarted = false }
    func send(_ packet: AudioPacket) { sent.append(packet) }
}

final class FakePermission: MicPermission {
    var state: PermissionState
    var grantsOnRequest = true
    private(set) var requestCount = 0

    init(_ state: PermissionState = .granted) { self.state = state }

    func request() async -> Bool {
        requestCount += 1
        state = grantsOnRequest ? .granted : .denied
        return grantsOnRequest
    }
}

@MainActor
final class FakeCamera: CodeCamera {
    var isSupported = true
    var state = PermissionState.granted
    var grantsOnRequest = true
    var duringRequest: () -> Void = {}
    private(set) var requestCount = 0

    nonisolated init() {}

    func request() async -> Bool {
        requestCount += 1
        duringRequest()
        state = grantsOnRequest ? .granted : .denied
        return grantsOnRequest
    }
}

final class FakePreferences: Preferences {
    var keepScreenAwake = false
    var preferredName: String?
    var appearanceMode: String?
    var accentColor: String?
    var onboardingStep: String?
    var onboardingCompletedAt: Date?
    var onboardingVersion: Int?
}

final class FakeScreen: ScreenWaking {
    private(set) var isKeptAwake = false
    func setKeepAwake(_ on: Bool) { isKeptAwake = on }
}

final class FakeStore: PairingStoring {
    var saved: Pairing?
    var failsToSave = false
    init(_ pairing: Pairing? = nil) { saved = pairing }
    var isLocked = false
    struct Locked: Error {}
    func read() throws -> Pairing? {
        if isLocked { throw Locked() }
        return saved
    }
    func save(_ pairing: Pairing) -> Bool {
        if failsToSave { return false }
        saved = pairing
        return true
    }
    func delete() { saved = nil }
}

@MainActor
struct Harness {
    let capture = FakeCapture()
    let permission: FakePermission
    let preferences = FakePreferences()
    let screen = FakeScreen()
    let clients = ClientLog()
    let mic: MicViewModel

    final class ClientLog { var all: [FakeClient] = [] }
    var client: FakeClient? { clients.all.last }

    init(permission state: PermissionState = .granted, pairing: Pairing? = .studio,
         timeout: Duration = .seconds(300)) {
        let permission = FakePermission(state)
        self.permission = permission
        let clients = clients
        mic = MicViewModel(
            capture: capture,
            makeClient: { _ in
                let client = FakeClient()
                clients.all.append(client)
                return client
            },
            permission: permission, preferences: preferences, screen: screen, unreachableTimeout: timeout)
        mic.use(pairing)
    }
}

extension Pairing {
    static let studio = Pairing.generate(macName: "Studio Mac")
    static let laptop = Pairing.generate(macName: "Travel Laptop")
}

/// Waits for callbacks that hop back to the main actor.
@MainActor
func eventually(_ condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
    for _ in 0..<200 {
        if condition() { return }
        try? await Task.sleep(for: .milliseconds(5))
    }
    XCTFail("Condition never became true", file: file, line: line)
}
