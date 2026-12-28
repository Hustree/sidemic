import Foundation
import MicKit
import Observation
import os

@MainActor
@Observable
final class MicViewModel {
    enum Status: Equatable {
        case off, starting, searching, live, muted, lost, interrupted, noWifi, microphoneDenied, networkDenied
        /// Showing the voice on this iPhone only. No client exists.
        case checking
    }

    static let unreachableMessage =
        "\(AppInfo.name) stopped the mic after 5 minutes without your Mac. Tap Start mic to try again."


    private(set) var isOn = false
    private(set) var isStarting = false
    private(set) var isMuted = false
    private(set) var isConnected = false
    private(set) var isInterrupted = false
    private(set) var isChecking = false
    private(set) var problem: MicClient.Problem?
    private(set) var hasConnected = false
    private(set) var isMicrophoneDenied = false
    /// What the grille shows. Zero whenever muted, paused or out of sight.
    private(set) var level: Float = 0
    private(set) var errorMessage: String?
    private(set) var pairing: Pairing?

    var keepScreenAwake: Bool {
        didSet {
            preferences.keepScreenAwake = keepScreenAwake
            applyScreenAwake()
        }
    }

    @ObservationIgnored private let capture: AudioCapturing
    @ObservationIgnored private let makeClient: (Pairing) -> StreamingClient
    @ObservationIgnored private let permission: MicPermission
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let screen: ScreenWaking
    @ObservationIgnored private var client: StreamingClient?
    @ObservationIgnored private let unreachableTimeout: Duration
    @ObservationIgnored private var releaseTask: Task<Void, Never>?
    @ObservationIgnored private var isInBackground = false
    /// Read by the capture queue for every block.
    @ObservationIgnored private let muteGate = OSAllocatedUnfairLock(initialState: false)
    /// Off screen there is nothing to draw, so the capture queue skips the meter.
    @ObservationIgnored private let meterGate = OSAllocatedUnfairLock(initialState: true)
    /// Bumped on every start and stop so late callbacks from an earlier run are ignored.
    @ObservationIgnored private var run = 0

    init(capture: AudioCapturing, makeClient: @escaping (Pairing) -> StreamingClient,
         permission: MicPermission, preferences: Preferences, screen: ScreenWaking,
         unreachableTimeout: Duration = .seconds(300)) {
        self.capture = capture
        self.makeClient = makeClient
        self.permission = permission
        self.preferences = preferences
        self.screen = screen
        self.unreachableTimeout = unreachableTimeout
        keepScreenAwake = preferences.keepScreenAwake
        isMicrophoneDenied = permission.state == .denied
    }

    var status: Status {
        if isMicrophoneDenied { return .microphoneDenied }
        if isStarting { return .starting }
        if isChecking { return isInterrupted ? .interrupted : .checking }
        if !isOn { return .off }
        if problem == .localNetworkDenied && !isConnected { return .networkDenied }
        if isInterrupted { return .interrupted }
        if isConnected { return isMuted ? .muted : .live }
        if problem == .noLocalNetwork { return .noWifi }
        return hasConnected ? .lost : .searching
    }

    func use(_ pairing: Pairing?) {
        stop()
        errorMessage = nil
        self.pairing = pairing
    }

    func toggle() async {
        if isOn || isStarting || isChecking { stop() } else { await start() }
    }

    func start() async {
        guard let pairing, !isOn, !isStarting else { return }
        if isChecking { stop() }
        guard let current = await begin() else { return }

        let client = makeClient(pairing)
        self.client = client
        client.onStateChange = { [weak self] state in
            Task { @MainActor in self?.clientChanged(state, run: current) }
        }
        client.onProblemChange = { [weak self] problem in
            Task { @MainActor in self?.problemChanged(problem, run: current) }
        }
        guard await startCapture(sendingTo: client, run: current) else { return }
        client.start()
        isOn = true
        applyScreenAwake()
        updateReleaseTimer()
    }

    /// Lights the grille from the microphone without a Mac. Nothing leaves the phone.
    func startCheck() async {
        guard !isOn, !isStarting, !isChecking else { return }
        guard let current = await begin() else { return }
        guard await startCapture(sendingTo: nil, run: current) else { return }
        isChecking = true
    }

    /// Asks for permission if needed. Returns the new run, or nil when the mic must not start.
    private func begin() async -> Int? {
        run += 1
        let current = run
        isStarting = true
        errorMessage = nil

        let allowed = switch permission.state {
        case .granted: true
        case .denied: false
        case .undetermined: await permission.request()
        }
        guard current == run else { return nil }
        isMicrophoneDenied = !allowed
        if !allowed { isStarting = false }
        return allowed ? current : nil
    }

    private func startCapture(sendingTo client: StreamingClient?, run current: Int) async -> Bool {
        capture.onEvent = { [weak self] event in
            Task { @MainActor in self?.captureChanged(event, run: current) }
        }
        capture.onBlock = blockHandler(client: client, run: current)
        do {
            try await capture.start()
        } catch {
            guard current == run else { return false }
            stop()
            errorMessage = error.localizedDescription
            return false
        }
        guard current == run else { return false }
        isStarting = false
        return true
    }

    func stop() {
        run += 1
        capture.onBlock = nil
        capture.onEvent = nil
        capture.stop()
        client?.onStateChange = nil
        client?.onProblemChange = nil
        client?.stop()
        client = nil
        isStarting = false
        isOn = false
        isConnected = false
        isInterrupted = false
        isChecking = false
        problem = nil
        hasConnected = false
        level = 0
        setMuted(false)
        applyScreenAwake()
        updateReleaseTimer()
    }

    func toggleMute() {
        guard isOn else { return }
        setMuted(!isMuted)
    }

    /// The app came back to the front, possibly after a visit to Settings.
    func becameActive() {
        isInBackground = false
        updateReleaseTimer()
        isMicrophoneDenied = permission.state == .denied
        guard isOn || isChecking else { return }
        capture.resumeIfNeeded()
    }

    /// A live session carries on with the screen locked. A mic check does not.
    func enteredBackground() {
        isInBackground = true
        if isChecking || (isStarting && client == nil) { stop() }
        updateReleaseTimer()
    }

    /// Holding the mic for a Mac that is gone only drains the battery.
    private func updateReleaseTimer() {
        guard isInBackground, isOn, !isConnected else {
            releaseTask?.cancel()
            releaseTask = nil
            return
        }
        guard releaseTask == nil else { return }
        releaseTask = Task { [weak self, unreachableTimeout] in
            try? await Task.sleep(for: unreachableTimeout)
            guard !Task.isCancelled, let self else { return }
            self.stop()
            self.errorMessage = Self.unreachableMessage
        }
    }

    /// The grille is only drawn while someone can see it.
    func setMeterVisible(_ visible: Bool) {
        meterGate.withLock { $0 = visible }
        if !visible { level = 0 }
    }

    private func setMuted(_ muted: Bool) {
        isMuted = muted
        muteGate.withLock { $0 = muted }
        if muted { level = 0 }
    }

    /// Muting happens here, before the network, so real audio never leaves the phone while muted.
    private func blockHandler(client: StreamingClient?, run: Int) -> (CapturedBlock) -> Void {
        let muteGate = muteGate
        let meterGate = meterGate
        var count = 0
        return { [weak self] block in
            let muted = muteGate.withLock { $0 }
            client?.send(AudioPacket(
                isMuted: muted, sampleRate: block.sampleRate,
                samples: muted ? [Int16](repeating: 0, count: block.samples.count) : block.samples))
            // The meter is capped at 20 updates a second.
            count += 1
            guard count % 5 == 1, meterGate.withLock({ $0 }) else { return }
            let level = muted ? 0 : block.level
            Task { @MainActor in self?.levelChanged(level, run: run) }
        }
    }

    private func levelChanged(_ new: Float, run: Int) {
        guard run == self.run, isOn || isChecking, !isMuted, !isInterrupted, meterGate.withLock({ $0 }) else { return }
        // Opens outward over a few frames and falls back a little slower.
        let next = new > level ? min(new, level + 0.25) : max(new, level - 0.12)
        if next != level { level = next }
    }

    private func clientChanged(_ state: MicClient.State, run: Int) {
        guard run == self.run else { return }
        isConnected = state == .connected
        if isConnected { hasConnected = true }
        updateReleaseTimer()
    }

    private func problemChanged(_ new: MicClient.Problem?, run: Int) {
        guard run == self.run else { return }
        problem = new
    }

    private func captureChanged(_ event: CaptureEvent, run: Int) {
        guard run == self.run else { return }
        isInterrupted = event == .interrupted
        if isInterrupted { level = 0 }
    }

    private func applyScreenAwake() {
        screen.setKeepAwake(isOn && keepScreenAwake)
    }
}
