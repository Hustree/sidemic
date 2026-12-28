import AVFoundation
import CoreAudio
import MicKit
import XCTest

final class AudioTests: XCTestCase {
    func testMissingDeviceStaysSilent() {
        let output = CoreAudioOutput(buffer: PlayoutBuffer(), deviceUID: "SideMic_Test_NoSuchDevice")
        XCTAssertEqual(output.update(shouldPlay: true), .missing)
        XCTAssertEqual(output.update(shouldPlay: false), .missing)
    }

    /// Uses a real output device that is not the default, and plays only silence.
    func testEngineBindsToTheRequestedDeviceNotTheDefault() throws {
        guard let uid = Self.nonDefaultOutputUID() else { throw XCTSkip("needs a second output device") }
        let output = CoreAudioOutput(buffer: PlayoutBuffer(), deviceUID: uid)
        XCTAssertEqual(output.update(shouldPlay: true), .playing)
        XCTAssertEqual(output.update(shouldPlay: true), .playing)
        XCTAssertEqual(output.update(shouldPlay: false), .idle)
    }

    /// A real client streams a tone to the real server and model, and the app's own source node renders it
    /// in an engine that has no hardware attached.
    @MainActor
    func testToneTravelsFromClientToRenderedSamples() throws {
        let playout = Playout()
        let output = FakeOutput()
        let store = FakeStore()
        let model = AppModel(
            store: store, history: FakeHistory(), audio: output, playout: playout,
            input: quietSwitcher(), log: FakeLog(),
            computerName: { "Test" }, makeServer: { MicServer(pairing: $0) })
        model.start()
        let client = MicClient(pairing: model.pairing)
        defer {
            client.stop()
            model.resetPairing()
        }

        // Exactly the target fill, so the buffer plays at normal speed and samples can be compared one to one.
        let tone = (0..<1_920).map { Int16(12_000 * sin(2 * Double.pi * 1_000 * Double($0) / 48_000)) }
        client.onStateChange = { state in
            guard state == .connected else { return }
            for start in stride(from: 0, to: tone.count, by: 480) {
                client.send(AudioPacket(isMuted: false, sampleRate: 48_000, samples: Array(tone[start..<start + 480])))
            }
        }
        client.start()
        let arrived = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in playout.buffer.bufferedSeconds >= 0.04 - 1e-9 }, object: nil)
        wait(for: [arrived], timeout: 15)
        XCTAssertTrue(output.isPlaying)
        XCTAssertEqual(model.state, .live)
        XCTAssertGreaterThan(model.level, 0.5)

        let rendered = try render(playout.buffer, blocks: 3, of: 480)
        XCTAssertEqual(rendered.count, 1_440)
        // The first block plays at exactly normal speed, so it matches sample for sample.
        let worst = zip(rendered.prefix(480), tone).map { abs($0 - Float($1) / 32768) }.max() ?? 1
        XCTAssertLessThan(worst, 0.0001)
        // Later blocks may run up to 0.5% slow while the buffer refills: still the same tone, with no gaps.
        let power = rendered.reduce(0) { $0 + $1 * $1 } / Float(rendered.count)
        XCTAssertEqual(power.squareRoot(), 12_000 / 32768 / Float(2).squareRoot(), accuracy: 0.005)
        let largestStep = zip(rendered, rendered.dropFirst()).map { abs($1 - $0) }.max() ?? 1
        XCTAssertLessThan(largestStep, 0.06)
    }

    private func render(_ playoutBuffer: PlayoutBuffer, blocks: Int, of frames: AVAudioFrameCount) throws -> [Float] {
        let engine = AVAudioEngine()
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: frames)
        CoreAudioOutput.connectSource(of: playoutBuffer, in: engine)
        try engine.start()
        defer { engine.stop() }
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: frames))
        var samples: [Float] = []
        for _ in 0..<blocks {
            XCTAssertEqual(try engine.renderOffline(frames, to: buffer), .success)
            let channel = try XCTUnwrap(buffer.floatChannelData?[0])
            samples += UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength))
        }
        return samples
    }

    private static func nonDefaultOutputUID() -> String? {
        let system = AudioObjectID(kAudioObjectSystemObject)
        func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal)
            -> AudioObjectPropertyAddress {
            AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        }
        var list = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &list, 0, nil, &size) == noErr else { return nil }
        var devices = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &list, 0, nil, &size, &devices) == noErr else { return nil }
        var defaultAddress = address(kAudioHardwarePropertyDefaultOutputDevice)
        var current = AudioDeviceID()
        var currentSize = UInt32(MemoryLayout<AudioDeviceID>.size)
        AudioObjectGetPropertyData(system, &defaultAddress, 0, nil, &currentSize, &current)

        for device in devices where device != current {
            var streams = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput)
            var streamSize: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(device, &streams, 0, nil, &streamSize) == noErr,
                  streamSize > 0 else { continue }
            var uidAddress = address(kAudioDevicePropertyDeviceUID)
            var uid: Unmanaged<CFString>?
            var uidSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            guard AudioObjectGetPropertyData(device, &uidAddress, 0, nil, &uidSize, &uid) == noErr,
                  let value = uid?.takeRetainedValue() else { continue }
            return value as String
        }
        return nil
    }
}
