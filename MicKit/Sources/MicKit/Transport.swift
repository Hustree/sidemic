import dnssd
import Foundation
import Network
import os
import Security

public enum MicTransport {
    public static let serviceType = "_sidemic._tcp"

    /// TLS with the pairing key as a pre-shared key: a device without the QR code cannot connect or listen in.
    static func parameters(for pairing: Pairing) -> NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.connectionTimeout = 5
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 2
        tcp.keepaliveInterval = 1
        tcp.keepaliveCount = 3

        let tls = NWProtocolTLS.Options()
        let options = tls.securityProtocolOptions
        let key = pairing.key.withUnsafeBytes { DispatchData(bytes: $0) }
        let identity = Data(pairing.macID.utf8).withUnsafeBytes { DispatchData(bytes: $0) }
        sec_protocol_options_add_pre_shared_key(options, key as __DispatchData, identity as __DispatchData)
        sec_protocol_options_append_tls_ciphersuite(
            options, tls_ciphersuite_t(rawValue: UInt16(TLS_PSK_WITH_AES_128_GCM_SHA256))!)
        sec_protocol_options_set_max_tls_protocol_version(options, .TLSv12)

        let parameters = NWParameters(tls: tls, tcp: tcp)
        parameters.serviceClass = .interactiveVoice
        return parameters
    }
}

/// Mac side: advertises itself and receives audio from one iPhone. The newest one to send audio wins.
/// Callbacks arrive on a private queue.
public final class MicServer {
    /// For the log only. Never carries the pairing key.
    public enum Event: Equatable {
        case listening
        /// A device reached this Mac but no audio came. The usual cause is an old pairing code.
        case refused(String)
        case ended(String)
    }

    public var onPacket: ((AudioPacket) -> Void)?
    public var onConnectedChange: ((Bool) -> Void)?
    public var onListenerError: ((String?) -> Void)?
    public var onEvent: ((Event) -> Void)?

    private let pairing: Pairing
    private let queue = DispatchQueue(label: "sidemic.server", qos: .userInteractive)
    private var listener: NWListener?
    private var active: NWConnection?
    /// Connections that have sent no audio yet, oldest first.
    private var pending: [Pending] = []
    private var isStopped = true
    private let maxPending: Int
    private let keyTimeout: TimeInterval

    public convenience init(pairing: Pairing) {
        self.init(pairing: pairing, maxPending: 8, keyTimeout: 5)
    }

    init(pairing: Pairing, maxPending: Int, keyTimeout: TimeInterval) {
        self.pairing = pairing
        self.maxPending = maxPending
        self.keyTimeout = keyTimeout
    }

    public func start() {
        queue.async {
            self.isStopped = false
            self.listen()
        }
    }

    public func stop() {
        queue.async {
            self.isStopped = true
            self.listener?.cancel()
            self.listener = nil
            self.pending.forEach { $0.connection.cancel() }
            self.pending = []
            self.active?.cancel()
            self.active = nil
        }
    }

    private func listen() {
        do {
            let listener = try NWListener(using: MicTransport.parameters(for: pairing))
            listener.service = NWListener.Service(name: pairing.macID, type: MicTransport.serviceType)
            listener.newConnectionHandler = { [weak self] in self?.accept($0) }
            listener.stateUpdateHandler = { [weak self] state in
                switch state {
                case .ready:
                    self?.onListenerError?(nil)
                    self?.onEvent?(.listening)
                case .waiting(let error): self?.onListenerError?(error.localizedDescription)
                case .failed(let error): self?.retryListening(error)
                default: break
                }
            }
            self.listener = listener
            listener.start(queue: queue)
        } catch {
            retryListening(error)
        }
    }

    private func retryListening(_ error: Error) {
        onListenerError?(error.localizedDescription)
        listener?.cancel()
        listener = nil
        queue.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self, !self.isStopped, self.listener == nil else { return }
            self.listen()
        }
    }

    private struct Pending {
        let connection: NWConnection
        let host: String
        /// The handshake is done, so the device holds the key.
        var isReady = false
    }

    /// Which waiting connection makes room for a new one. Those without the key go before those with it, then the
    /// address holding the most loses its oldest, so a device at one address cannot push out the iPhone. One that
    /// uses many addresses still can.
    static func victim(among waiting: [(host: String, isReady: Bool)]) -> Int? {
        let unproven = waiting.indices.filter { !waiting[$0].isReady }
        let candidates = unproven.isEmpty ? Array(waiting.indices) : unproven
        let counts = candidates.reduce(into: [String: Int]()) { $0[waiting[$1].host, default: 0] += 1 }
        let most = counts.values.max()
        return candidates.first { counts[waiting[$0].host] == most }
    }

    private static func host(of connection: NWConnection) -> String {
        if case .hostPort(let host, _) = connection.endpoint { return "\(host)" }
        return "\(connection.endpoint)"
    }

    private func accept(_ connection: NWConnection) {
        if pending.count >= maxPending,
           let index = Self.victim(among: pending.map { (host: $0.host, isReady: $0.isReady) }) {
            drop(pending[index].connection, "too many waiting connections")
        }
        pending.append(Pending(connection: connection, host: Self.host(of: connection)))
        queue.asyncAfter(deadline: .now() + keyTimeout) { [weak self, weak connection] in
            // One that holds the key may stay silent: an iPhone in a phone call has no audio to send yet.
            guard let self, let connection,
                  self.pending.contains(where: { $0.connection === connection && !$0.isReady }) else { return }
            self.drop(connection, "no pairing key in time")
        }
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            guard let self, let connection else { return }
            switch state {
            case .ready:
                if let index = self.pending.firstIndex(where: { $0.connection === connection }) {
                    self.pending[index].isReady = true
                }
                self.receiveHeader(connection)
            case .failed(let error): self.drop(connection, error.localizedDescription)
            case .cancelled: self.drop(connection, "cancelled")
            default: break
            }
        }
        connection.start(queue: queue)
    }

    /// A connection takes over when its audio starts, not when it opens: an iPhone that retries can leave behind
    /// an open connection it will never use, and that one must not cut off the one in use.
    private func promote(_ connection: NWConnection) {
        guard removePending(connection) else { return }
        let previous = active
        active = connection
        if let previous {
            previous.cancel()
            onEvent?(.ended("a newer connection took over"))
        }
        onConnectedChange?(true)
    }

    private func drop(_ connection: NWConnection, _ reason: String) {
        if removePending(connection) { onEvent?(.refused(reason)) }
        connection.cancel()
        guard active === connection else { return }
        active = nil
        onEvent?(.ended(reason))
        onConnectedChange?(false)
    }

    private func removePending(_ connection: NWConnection) -> Bool {
        guard let index = pending.firstIndex(where: { $0.connection === connection }) else { return false }
        pending.remove(at: index)
        return true
    }

    private func receiveHeader(_ connection: NWConnection) {
        let size = AudioPacket.headerSize
        connection.receive(minimumIncompleteLength: size, maximumLength: size) { [weak self] data, _, _, error in
            guard let self else { return }
            guard let data, let header = try? AudioPacket.decodeHeader(data) else {
                return self.drop(connection, Self.reason(data, error))
            }
            self.promote(connection)
            self.receivePayload(connection, header)
        }
    }

    private func receivePayload(_ connection: NWConnection, _ header: AudioPacket.Header) {
        let size = header.payloadSize
        connection.receive(minimumIncompleteLength: size, maximumLength: size) { [weak self] data, _, _, error in
            guard let self else { return }
            guard let data, let packet = try? AudioPacket.decode(header: header, payload: data) else {
                return self.drop(connection, Self.reason(data, error))
            }
            if self.active === connection { self.onPacket?(packet) }
            self.receiveHeader(connection)
        }
    }

    private static func reason(_ data: Data?, _ error: NWError?) -> String {
        if let error { return error.localizedDescription }
        return data == nil ? "closed by the iPhone" : "unreadable audio"
    }
}

/// iPhone side: finds the paired Mac on the local network and reconnects by itself until stopped.
/// Callbacks arrive on a private queue.
public final class MicClient {
    public enum State: Equatable { case stopped, searching, connected }

    /// Why the Mac cannot be reached, when the iPhone itself is the cause.
    public enum Problem: Equatable { case localNetworkDenied, noLocalNetwork }

    /// The app sets and clears these on its own thread while the client's queue calls them.
    public var onStateChange: ((State) -> Void)? {
        get { handlers.withLockUnchecked { $0.state } }
        set { handlers.withLockUnchecked { $0.state = newValue } }
    }
    public var onProblemChange: ((Problem?) -> Void)? {
        get { handlers.withLockUnchecked { $0.problem } }
        set { handlers.withLockUnchecked { $0.problem = newValue } }
    }

    private struct Handlers {
        var state: ((State) -> Void)?
        var problem: ((Problem?) -> Void)?
    }
    private let handlers = OSAllocatedUnfairLock(uncheckedState: Handlers())

    /// Audio older than this is worthless on a live call, so packets are dropped instead of queued.
    private static let maxUnsentPackets = 20

    private let pairing: Pairing
    private let queue = DispatchQueue(label: "sidemic.client", qos: .userInteractive)
    private var connection: NWConnection?
    private var unsent = 0
    private var state = State.stopped {
        didSet { if state != oldValue { onStateChange?(state) } }
    }
    private var problem: Problem? {
        didSet { if problem != oldValue { onProblemChange?(problem) } }
    }
    private var pathMonitor: NWPathMonitor?

    private let connectTimeout: TimeInterval

    /// Long enough for one attempt to find the Mac and try each of its addresses.
    public convenience init(pairing: Pairing) { self.init(pairing: pairing, connectTimeout: 8) }

    init(pairing: Pairing, connectTimeout: TimeInterval) {
        self.pairing = pairing
        self.connectTimeout = connectTimeout
    }

    public func start() {
        queue.async {
            guard self.state == .stopped else { return }
            self.state = .searching
            let monitor = NWPathMonitor()
            monitor.start(queue: self.queue)
            self.pathMonitor = monitor
            self.connect()
        }
    }

    public func stop() {
        queue.async {
            self.state = .stopped
            self.problem = nil
            self.pathMonitor?.cancel()
            self.pathMonitor = nil
            self.connection?.cancel()
            self.connection = nil
        }
    }

    public func send(_ packet: AudioPacket) {
        queue.async {
            guard self.state == .connected, let connection = self.connection,
                  self.unsent < Self.maxUnsentPackets else { return }
            self.unsent += 1
            connection.send(content: packet.encoded(), completion: .contentProcessed { _ in
                guard self.connection === connection else { return }
                self.unsent -= 1
            })
        }
    }

    private func connect() {
        let endpoint = NWEndpoint.service(
            name: pairing.macID, type: MicTransport.serviceType, domain: "local.", interface: nil)
        let connection = NWConnection(to: endpoint, using: MicTransport.parameters(for: pairing))
        self.connection = connection
        unsent = 0
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            guard let self, let connection, self.connection === connection else { return }
            switch state {
            case .ready:
                self.state = .connected
                self.problem = nil
                self.watchForClose(connection)
            case .waiting(let error), .failed(let error):
                self.problem = Self.problem(
                    isDenied: connection.currentPath?.unsatisfiedReason == .localNetworkDenied || error.isPolicyDenied,
                    interfaces: self.pathMonitor?.currentPath.availableInterfaces.map(\.type))
                self.reconnect(after: connection)
            default: break
            }
        }
        connection.start(queue: queue)
        // A connection the Mac closes during the handshake can stay in `preparing` for good, with no error.
        queue.asyncAfter(deadline: .now() + connectTimeout) { [weak self, weak connection] in
            guard let self, let connection, self.state == .searching else { return }
            self.reconnect(after: connection)
        }
    }

    static func problem(isDenied: Bool, interfaces: [NWInterface.InterfaceType]?) -> Problem? {
        if isDenied { return .localNetworkDenied }
        guard let interfaces else { return nil }
        return interfaces.contains { $0 == .wifi || $0 == .wiredEthernet } ? nil : .noLocalNetwork
    }

    /// The Mac never sends data, so any receive result means the connection has ended.
    private func watchForClose(_ connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1) { [weak self] _, _, _, _ in
            self?.reconnect(after: connection)
        }
    }

    private func reconnect(after old: NWConnection) {
        guard connection === old, state != .stopped else { return }
        old.cancel()
        connection = nil
        state = .searching
        queue.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self, self.state == .searching, self.connection == nil else { return }
            self.connect()
        }
    }
}

private extension NWError {
    var isPolicyDenied: Bool {
        if case .dns(let code) = self { return code == DNSServiceErrorType(kDNSServiceErr_PolicyDenied) }
        return false
    }
}
