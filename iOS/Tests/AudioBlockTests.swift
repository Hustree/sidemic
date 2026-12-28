import MicKit
import XCTest
@testable import SideMic

final class AudioBlockTests: XCTestCase {
    func testConversionClipsAndRounds() {
        XCTAssertEqual(SampleBlocker.int16(0), 0)
        XCTAssertEqual(SampleBlocker.int16(1), 32767)
        XCTAssertEqual(SampleBlocker.int16(-1), -32767)
        XCTAssertEqual(SampleBlocker.int16(3), 32767)
        XCTAssertEqual(SampleBlocker.int16(-3), -32767)
        XCTAssertEqual(SampleBlocker.int16(0.5), 16384)
        XCTAssertEqual(SampleBlocker.int16(.nan), 0)
    }

    func testBlocksAreTenMillisecondsAtTheHardwareRate() {
        for (rate, size) in [(48_000.0, 480), (44_100.0, 441), (16_000.0, 160)] {
            var blocker = SampleBlocker(sampleRate: rate)
            let input = [Float](repeating: 0.25, count: size * 2 + 7)
            let blocks = input.withUnsafeBufferPointer { blocker.append($0) }
            XCTAssertEqual(blocks.map(\.samples.count), [size, size])
            XCTAssertEqual(blocks.first?.sampleRate, UInt32(rate))
            XCTAssertLessThanOrEqual(size, AudioPacket.maxSamples)
        }
    }

    func testLeftoverSamplesCarryOverInOrder() {
        var blocker = SampleBlocker(sampleRate: 16_000)
        let input = (0..<320).map { Float($0) / 1000 }
        let first = Array(input[0..<100]).withUnsafeBufferPointer { blocker.append($0) }
        let rest = Array(input[100...]).withUnsafeBufferPointer { blocker.append($0) }
        XCTAssertTrue(first.isEmpty)
        XCTAssertEqual(rest.flatMap(\.samples), input.map(SampleBlocker.int16))
    }

    func testLevelRange() {
        XCTAssertEqual(SampleBlocker.level([Float](repeating: 0, count: 10)), 0)
        XCTAssertEqual(SampleBlocker.level([Float](repeating: 1, count: 10)), 1)
        XCTAssertEqual(SampleBlocker.level([Float](repeating: 0.1, count: 10)), Float(2) / 3, accuracy: 0.001)
    }

    func testRingKeepsOrderAcrossWrapAndDropsWhenFull() {
        let ring = SampleRing(capacity: 8)
        var out = [Float](repeating: 0, count: 16)
        func write(_ values: [Float], stride: Int = 1) {
            values.withUnsafeBufferPointer { ring.write($0.baseAddress!, count: values.count / stride, stride: stride) }
        }
        func read() -> [Float] {
            let n = out.withUnsafeMutableBufferPointer { ring.read(into: $0.baseAddress!, max: $0.count) }
            return Array(out[0..<n])
        }
        write([1, 2, 3, 4, 5])
        XCTAssertEqual(read(), [1, 2, 3, 4, 5])
        write([6, 7, 8, 9, 10, 11, 12, 13, 14, 15])
        XCTAssertEqual(read(), [6, 7, 8, 9, 10, 11, 12, 13])
        XCTAssertEqual(read(), [])
        write([1, -1, 2, -2], stride: 2)
        XCTAssertEqual(read(), [1, 2])
    }
}
