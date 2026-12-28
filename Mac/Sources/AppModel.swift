import Foundation
import MicKit
import Observation

enum PanelState: Equatable {
    case notPaired
    case waiting
    case live
    case muted
    case driverMissing
    case outputFailed(String)
    case listenerError(String)

    var menuSymbol: String {
        switch self {
        case .notPaired, .waiting: "mic"
        case .live: "mic.fill"
        case .muted: "mic.slash.fill"
        case .driverMissing, .outputFailed, .listenerError: "mic.badge.xmark"
        }
    }

    var menuLabel: String {
        switch self {
        case .notPaired, .waiting: "\(AppName.display), waiting for your iPhone"
        case .live: "\(AppName.display), live"
        case .muted: "\(AppName.display), muted"
        case .driverMissing, .outputFailed, .listenerError: "\(AppName.display), needs attention"
        }
    }

    var needsAttention: Bool {
        switch self {
        case .driverMissing, .outputFailed, .listenerError: true
        case .notPaired, .waiting, .live, .muted: false
        }
    }

    /// States where the pairing code is on screen without being asked for.
    var showsCodeByDefault: Bool { self == .notPaired || self == .waiting }
}

@MainActor @Observable
final class AppModel {
    private(set) var pairing: Pairing
    private(set) var keychainFailed = false
    private(set) var isConnected = false
    private(set) var isMuted = false
    private(set) var output = OutputState.idle
    private(set) var listenerError: String?
    private(set) var hasConnected: Bool
    var isCodeRequested = false
    var isConfirmingReset = false
    var isPanelVisible = false

    private let store: PairingStoring
    private let history: PairingHistory
    private let audio: AudioOutputting
    private let playout: Playout
    private let makeServer: (Pairing) -> MicServing
    private let computerName: () -> String
    private var server: MicServing?
    private var generation = 0

    init(
        store: PairingStoring,
        history: PairingHistory,
        audio: AudioOutputting,
        playout: Playout,
        computerName: @escaping () -> String,
        makeServer: @escaping (Pairing) -> MicServing
    ) {
        self.store = store
        self.history = history
        self.audio = audio
        self.playout = playout
        self.computerName = computerName
        self.makeServer = makeServer
        hasConnected = history.hasConnected
        do {
            if let saved = try store.read() {
                pairing = saved
            } else {
                let new = Pairing.generate(macName: computerName())
                pairing = new
                keychainFailed = !store.save(new)
                history.hasConnected = false
                hasConnected = false
            }
        } catch {
            // Leave the saved pairing alone: this code lasts until the app quits, and the real one is tried again next time.
            pairing = .generate(macName: computerName())
            keychainFailed = true
        }
    }

    static func live() -> AppModel {
        let playout = Playout()
        return AppModel(
            store: PairingStore(service: "com.joshuabascos.sidemic.mac"),
            history: DefaultsPairingHistory(),
            audio: CoreAudioOutput(buffer: playout.buffer),
            playout: playout,
            computerName: { ComputerName.current },
            makeServer: { MicServer(pairing: $0) })
    }

    var state: PanelState {
        if output == .missing { return .driverMissing }
        if case .failed(let detail) = output { return .outputFailed(detail) }
        if isConnected { return isMuted ? .muted : .live }
        if let listenerError { return .listenerError(listenerError) }
        return hasConnected ? .waiting : .notPaired
    }

    var showsCode: Bool { state.showsCodeByDefault || isCodeRequested }

    /// Read by the meter while it draws.
    var level: Double { playout.level }

    func start() {
        audio.onChange = { [weak self] in
            MainActor.assumeIsolated { self?.updateAudio() }
        }
        updateAudio()
        startServer()
    }

    /// Makes a new key, which shuts out the iPhone that had the old one.
    func resetPairing() {
        isConfirmingReset = false
        server?.stop()
        server = nil
        // A stopped server reports nothing more, so clear its state here.
        isConnected = false
        isMuted = false
        listenerError = nil
        playout.connectionEnded()
        updateAudio()

        pairing = .generate(macName: computerName())
        keychainFailed = !store.save(pairing)
        history.hasConnected = false
        hasConnected = false
        isCodeRequested = false
        startServer()
    }

    private func updateAudio() {
        let new = audio.update(shouldPlay: isConnected)
        if new != output { output = new }
    }

    private func startServer() {
        generation += 1
        let current = generation
        let server = makeServer(pairing)
        let playout = playout

        // Server callbacks arrive on its queue. The buffer is prepared there, ahead of the first packet,
        // and only the changes the panel shows are passed on to the main queue.
        server.onConnectedChange = { [weak self] connected in
            if connected { playout.connectionStarted() } else { playout.connectionEnded() }
            Self.onMain {
                guard let self, self.generation == current else { return }
                self.connectionChanged(connected)
            }
        }
        server.onPacket = { [weak self] packet in
            guard let muted = playout.receive(packet) else { return }
            Self.onMain {
                guard let self, self.generation == current else { return }
                self.isMuted = muted
            }
        }
        server.onListenerError = { [weak self] error in
            Self.onMain {
                guard let self, self.generation == current else { return }
                self.listenerError = error
            }
        }
        self.server = server
        server.start()
    }

    private func connectionChanged(_ connected: Bool) {
        isConnected = connected
        isMuted = false
        if connected {
            isCodeRequested = false
            hasConnected = true
            history.hasConnected = true
        }
        updateAudio()
    }

    /// Keeps the order of events, and runs at once when already on the main thread.
    private nonisolated static func onMain(_ work: @escaping @MainActor @Sendable () -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated(work)
        } else {
            DispatchQueue.main.async { MainActor.assumeIsolated(work) }
        }
    }
}
