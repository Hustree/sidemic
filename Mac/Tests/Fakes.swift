import Foundation
import MicKit

final class FakeServer: MicServing {
    var onPacket: ((AudioPacket) -> Void)?
    var onConnectedChange: ((Bool) -> Void)?
    var onListenerError: ((String?) -> Void)?
    var onEvent: ((MicServer.Event) -> Void)?
    let pairing: Pairing
    private(set) var isRunning = false

    init(pairing: Pairing) { self.pairing = pairing }
    func start() { isRunning = true }
    func stop() { isRunning = false }
}

final class FakeOutput: AudioOutputting {
    var onChange: (() -> Void)?
    var hasDevice = true
    var failure: String?
    private(set) var isPlaying = false

    func update(shouldPlay: Bool) -> OutputState {
        if let failure { return .failed(failure) }
        isPlaying = hasDevice && shouldPlay
        return !hasDevice ? .missing : shouldPlay ? .playing : .idle
    }
}

final class FakeStore: PairingStoring {
    var saved: Pairing?
    var saveWorks = true
    var readWorks = true
    func read() throws -> Pairing? {
        guard readWorks else { throw CocoaError(.fileReadNoPermission) }
        return saved
    }
    func save(_ pairing: Pairing) -> Bool {
        if saveWorks { saved = pairing }
        return saveWorks
    }
}

final class FakeHistory: PairingHistory {
    var hasConnected = false
}

final class FakeInput: SystemInputControlling {
    var onChange: (() -> Void)?
    var devices: Set<String> = ["Desk", "Headset", CoreAudioOutput.deviceUID]
    private(set) var current: String? = "Desk"

    func select(_ uid: String) -> Bool {
        guard devices.contains(uid) else { return false }
        current = uid
        onChange?()
        return true
    }
}

final class FakeLog: EventLogging, @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [String] = []
    var lines: [String] { lock.withLock { stored } }
    func write(_ message: String) { lock.withLock { stored.append(message) } }
}

/// Settings that vanish with the test.
func temporaryDefaults() -> UserDefaults {
    let name = "sidemic.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}

@MainActor
func quietSwitcher() -> InputSwitcher {
    InputSwitcher(input: FakeInput(), defaults: temporaryDefaults(), log: FakeLog())
}

@MainActor
final class Harness {
    let input = FakeInput()
    let log = FakeLog()
    let defaults = temporaryDefaults()
    func automatic() { defaults.set(InputMode.automatic.rawValue, forKey: "inputMode") }
    let store = FakeStore()
    let history = FakeHistory()
    let output = FakeOutput()
    let playout = Playout()
    private(set) var servers: [FakeServer] = []
    private(set) var model: AppModel!
    var server: FakeServer { servers[servers.count - 1] }

    init(configure: (Harness) -> Void = { _ in }) {
        configure(self)
        model = AppModel(
            store: store, history: history, audio: output, playout: playout,
            input: InputSwitcher(input: input, defaults: defaults, log: log, restoreDelay: 0.05, noticeTime: 0.1), log: log,
            computerName: { "Studio Mac" },
            makeServer: { [unowned self] pairing in
                let server = FakeServer(pairing: pairing)
                servers.append(server)
                return server
            })
        model.start()
    }

    func packet(muted: Bool = false, level: Int16 = 8_000) -> AudioPacket {
        AudioPacket(isMuted: muted, sampleRate: 48_000, samples: [Int16](repeating: muted ? 0 : level, count: 480))
    }
}
