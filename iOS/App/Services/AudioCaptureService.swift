import AVFoundation
import os

struct CaptureError: LocalizedError {
    var errorDescription: String? {
        "\(AppInfo.name) could not use the microphone. Close other apps that are recording, then try again."
    }
}

/// Microphone capture for the lowest practical delay.
/// The audio thread only copies samples into a ring. A separate queue turns them into blocks.
final class AudioCaptureService: AudioCapturing, @unchecked Sendable {
    /// The app sets and clears these on the main thread while the capture queues call them.
    var onBlock: ((CapturedBlock) -> Void)? {
        get { handlers.withLockUnchecked { $0.block } }
        set { handlers.withLockUnchecked { $0.block = newValue } }
    }
    var onEvent: ((CaptureEvent) -> Void)? {
        get { handlers.withLockUnchecked { $0.event } }
        set { handlers.withLockUnchecked { $0.event = newValue } }
    }

    private struct Handlers {
        var block: ((CapturedBlock) -> Void)?
        var event: ((CaptureEvent) -> Void)?
    }
    private let handlers = OSAllocatedUnfairLock(uncheckedState: Handlers())

    /// All engine and session state is touched only on this queue.
    private let control = DispatchQueue(label: "sidemic.capture.control", qos: .userInitiated)
    private let drain = DispatchQueue(label: "sidemic.capture.drain", qos: .userInteractive)
    private let session = AVAudioSession.sharedInstance()
    private var engine: AVAudioEngine?
    private var reader: DispatchSourceTimer?
    private var isWanted = false
    private var isInterrupted = false
    private var rebuildWork: DispatchWorkItem?
    private var observers: [NSObjectProtocol] = []

    init() { observe() }

    deinit { observers.forEach(NotificationCenter.default.removeObserver) }

    func start() async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            control.async {
                self.isWanted = true
                self.isInterrupted = false
                do {
                    try self.build()
                    done.resume()
                } catch {
                    self.shutDown()
                    done.resume(throwing: CaptureError())
                }
            }
        }
    }

    func stop() {
        control.async { self.shutDown() }
    }

    func resumeIfNeeded() {
        control.async {
            guard self.isWanted, self.engine?.isRunning != true else { return }
            self.rebuild()
        }
    }

    private func shutDown() {
        isWanted = false
        isInterrupted = false
        rebuildWork?.cancel()
        teardown()
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func build() throws {
        teardown()
        try session.setCategory(.record, mode: .default, options: [.allowBluetoothHFP])
        // Preferences are hints. The hardware format below is what counts.
        try? session.setPreferredSampleRate(48_000)
        try? session.setPreferredIOBufferDuration(0.01)
        try session.setActive(true)

        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate >= 8_000, format.channelCount > 0,
              format.commonFormat == .pcmFormatFloat32 else { throw CaptureError() }

        let ring = SampleRing(capacity: 1 << 16)
        // Realtime thread: copy only. No allocation, locks, logging or concurrency.
        let sink = AVAudioSinkNode { _, frames, list in
            let buffer = list.pointee.mBuffers
            guard let data = buffer.mData else { return noErr }
            ring.write(data.assumingMemoryBound(to: Float.self), count: Int(frames),
                       stride: Int(buffer.mNumberChannels))
            return noErr
        }
        engine.attach(sink)
        engine.connect(input, to: sink, format: format)
        engine.prepare()
        try engine.start()
        self.engine = engine
        startReader(ring, sampleRate: format.sampleRate)
    }

    private func startReader(_ ring: SampleRing, sampleRate: Double) {
        var blocker = SampleBlocker(sampleRate: sampleRate)
        var scratch = [Float](repeating: 0, count: 4096)
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: drain)
        timer.schedule(deadline: .now(), repeating: .milliseconds(5), leeway: .milliseconds(1))
        timer.setEventHandler { [weak self] in
            var blocks: [CapturedBlock] = []
            scratch.withUnsafeMutableBufferPointer { buffer in
                guard let base = buffer.baseAddress else { return }
                while case let n = ring.read(into: base, max: buffer.count), n > 0 {
                    blocks += blocker.append(UnsafeBufferPointer(start: base, count: n))
                }
            }
            blocks.forEach { self?.onBlock?($0) }
        }
        timer.resume()
        reader = timer
    }

    private func teardown() {
        engine?.stop()
        engine = nil
        reader?.cancel()
        reader = nil
    }

    private func rebuild() {
        guard isWanted else { return }
        do {
            try build()
            isInterrupted = false
            onEvent?(.resumed)
        } catch {
            teardown()
            onEvent?(.interrupted)
            scheduleRebuild(after: 2)
        }
    }

    /// Route changes arrive in bursts, so wait for them to settle.
    private func scheduleRebuild(after seconds: Double) {
        rebuildWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.isInterrupted else { return }
            self.rebuild()
        }
        rebuildWork = work
        control.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func observe() {
        func on(_ name: Notification.Name, _ handle: @escaping (AudioCaptureService, Notification) -> Void) {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) {
                [weak self] note in
                self?.control.async {
                    guard let self, self.isWanted else { return }
                    handle(self, note)
                }
            })
        }

        on(AVAudioSession.interruptionNotification) { service, note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            switch type {
            case .began:
                service.isInterrupted = true
                service.rebuildWork?.cancel()
                service.teardown()
                service.onEvent?(.interrupted)
            case .ended:
                service.isInterrupted = false
                service.rebuild()
            @unknown default:
                break
            }
        }
        on(AVAudioSession.routeChangeNotification) { service, note in
            guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: raw),
                  reason == .newDeviceAvailable || reason == .oldDeviceUnavailable else { return }
            service.scheduleRebuild(after: 0.2)
        }
        on(.AVAudioEngineConfigurationChange) { service, note in
            guard let engine = service.engine, note.object as? AVAudioEngine === engine,
                  !engine.isRunning else { return }
            service.scheduleRebuild(after: 0.2)
        }
        on(AVAudioSession.mediaServicesWereResetNotification) { service, _ in
            service.isInterrupted = false
            service.teardown()
            service.scheduleRebuild(after: 0.5)
        }
    }
}
