import Foundation
import MicKit

final class FakeServer: MicServing {
    var onPacket: ((AudioPacket) -> Void)?
    var onConnectedChange: ((Bool) -> Void)?
    var onListenerError: ((String?) -> Void)?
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

@MainActor
final class Harness {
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
