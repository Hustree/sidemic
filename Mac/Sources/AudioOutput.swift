import AVFoundation
import CoreAudio
import MicKit

enum OutputState: Equatable {
    /// The device is there but nothing needs to play.
    case idle
    case playing
    /// The SideMic audio device is not on this Mac.
    case missing
    case failed(String)

    var logText: String {
        switch self {
        case .idle: "stopped"
        case .playing: "playing into SideMic"
        case .missing: "the SideMic driver is missing"
        case .failed(let detail): "failed, \(detail)"
        }
    }
}

protocol AudioOutputting: AnyObject {
    /// Called on the main queue when devices or the engine change. Call `update` again in response.
    var onChange: (() -> Void)? { get set }
    /// Starts or stops playing to match `shouldPlay`. Safe to call repeatedly.
    func update(shouldPlay: Bool) -> OutputState
}

/// Plays the buffer into the SideMic device and nowhere else.
/// If that device cannot be used, nothing plays: the default output is never a fallback.
/// Used from the main thread only.
final class CoreAudioOutput: AudioOutputting, @unchecked Sendable {
    static let deviceUID = "SideMic_UID"

    var onChange: (() -> Void)?

    private let uid: String
    private let buffer: PlayoutBuffer
    private var engine: AVAudioEngine?
    private var engineDevice: AudioDeviceID?
    private var configurationObserver: NSObjectProtocol?
    private var devicesListener: AudioObjectPropertyListenerBlock?
    private var devicesAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDevices,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain)

    init(buffer: PlayoutBuffer, deviceUID: String = CoreAudioOutput.deviceUID) {
        self.buffer = buffer
        uid = deviceUID
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.onChange?() }
        devicesListener = listener
        AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject), &devicesAddress, .main, listener)
    }

    deinit {
        stop()
        if let devicesListener {
            AudioObjectRemovePropertyListenerBlock(
                AudioObjectID(kAudioObjectSystemObject), &devicesAddress, .main, devicesListener)
        }
    }

    func update(shouldPlay: Bool) -> OutputState {
        guard let device = Self.device(uid: uid) else {
            stop()
            return .missing
        }
        guard shouldPlay else {
            stop()
            return .idle
        }
        if let engine, engine.isRunning, engineDevice == device, Self.currentDevice(of: engine) == device {
            return .playing
        }
        stop()
        do {
            try start(on: device)
            return .playing
        } catch {
            stop()
            return .failed(error.localizedDescription)
        }
    }

    /// The first start in a process takes a second or more while macOS loads its audio parts.
    /// Doing it once with silence when the app opens keeps the first words of the first call.
    func warmUp() {
        guard engine == nil, let device = Self.device(uid: uid) else { return }
        try? start(on: device)
        stop()
    }

    private func start(on device: AudioDeviceID) throws {
        let engine = AVAudioEngine()
        self.engine = engine
        // A new engine points at the default output, so bind it to our device before anything plays.
        try engine.outputNode.auAudioUnit.setDeviceID(device)
        Self.connectSource(of: buffer, in: engine)
        engine.prepare()
        guard Self.currentDevice(of: engine) == device else { throw OutputError.wrongDevice }
        try engine.start()
        guard Self.currentDevice(of: engine) == device else { throw OutputError.wrongDevice }
        engineDevice = device
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in self?.onChange?() }
    }

    private func stop() {
        configurationObserver.map(NotificationCenter.default.removeObserver)
        configurationObserver = nil
        engine?.stop()
        engine = nil
        engineDevice = nil
    }

    /// Feeds the output straight from the buffer. A mixer in between would filter and delay the voice.
    static func connectSource(of buffer: PlayoutBuffer, in engine: AVAudioEngine) {
        // The arguments are constants that always make a valid format.
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1) ?? AVAudioFormat()
        let source = sourceNode(buffer: buffer, format: format)
        engine.attach(source)
        // State the format: a node that is not yet connected reports 44.1 kHz stereo, which would resample the voice.
        engine.connect(source, to: engine.outputNode, format: format)
    }

    /// The render block runs on the audio thread: it only reads the buffer.
    private static func sourceNode(buffer: PlayoutBuffer, format: AVAudioFormat) -> AVAudioSourceNode {
        AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList in
            for output in UnsafeMutableAudioBufferListPointer(audioBufferList) {
                guard let data = output.mData else { continue }
                buffer.render(into: data.assumingMemoryBound(to: Float.self), count: Int(frameCount))
            }
            return noErr
        }
    }

    static func device(uid: String) -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyTranslateUIDToDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var name = uid as CFString
        var device = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = withUnsafeMutablePointer(to: &name) {
            AudioObjectGetPropertyData(
                AudioObjectID(kAudioObjectSystemObject), &address,
                UInt32(MemoryLayout<CFString>.size), $0, &size, &device)
        }
        return status == noErr && device != kAudioObjectUnknown ? device : nil
    }

    static func currentDevice(of engine: AVAudioEngine) -> AudioDeviceID {
        engine.outputNode.auAudioUnit.deviceID
    }

    private enum OutputError: LocalizedError {
        case wrongDevice
        var errorDescription: String? { "The Mac did not switch to the \(AppName.display) device." }
    }
}
