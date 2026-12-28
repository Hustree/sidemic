import Foundation
import os

/// Sits between the network and the Mac's audio clock.
/// It absorbs Wi-Fi jitter, converts the sample rate, and nudges playback speed by up to 0.5%
/// so the iPhone and Mac clocks never drift apart over a long call.
public final class PlayoutBuffer {
    public struct Stats: Equatable, Sendable {
        /// Times playback ran out of audio and went silent.
        public var dropouts = 0
        /// Times late audio was thrown away to catch up.
        public var skips = 0
    }

    private let lock = OSAllocatedUnfairLock()
    private let outputRate: Double
    private let targetSeconds: Double
    private let maxSeconds: Double
    private var ring: [Float]
    private var writeIndex = 0
    private var readPosition = 0.0
    private var inputRate: Double
    private var smoothedFill = 0.0
    private var isPrimed = false
    private var counts = Stats()

    public init(outputRate: Double = 48_000, targetSeconds: Double = 0.04, maxSeconds: Double = 0.2) {
        self.outputRate = outputRate
        self.targetSeconds = targetSeconds
        self.maxSeconds = maxSeconds
        self.inputRate = outputRate
        ring = [Float](repeating: 0, count: 1 << 17)
    }

    private var fill: Double { Double(writeIndex) - readPosition }

    public var bufferedSeconds: Double { lock.withLock { fill / inputRate } }

    /// Counted since the last `reset`.
    public var stats: Stats { lock.withLock { counts } }

    public func reset() {
        lock.withLock {
            resetLocked()
            counts = Stats()
        }
    }

    private func resetLocked() {
        writeIndex = 0
        readPosition = 0
        smoothedFill = 0
        isPrimed = false
    }

    public func write(_ samples: [Int16], sampleRate: Double) {
        lock.withLock {
            if sampleRate != inputRate {
                inputRate = sampleRate
                resetLocked()
            }
            for s in samples {
                ring[writeIndex & (ring.count - 1)] = Float(s) / 32768
                writeIndex += 1
            }
            if fill > maxSeconds * inputRate {
                // Before playback starts nobody is listening, so nothing is lost.
                if isPrimed { counts.skips += 1 }
                readPosition = Double(writeIndex) - targetSeconds * inputRate
                smoothedFill = fill
            }
        }
    }

    /// Fills `out` completely, with silence when there is no audio. Called from the audio thread.
    public func render(into out: UnsafeMutablePointer<Float>, count: Int) {
        lock.withLockUnchecked {
            let target = targetSeconds * inputRate
            if !isPrimed, fill >= target {
                isPrimed = true
                smoothedFill = fill
            }
            guard isPrimed else {
                out.update(repeating: 0, count: count)
                return
            }
            smoothedFill += (fill - smoothedFill) * 0.02
            let correction = min(max((smoothedFill - target) / target * 0.01, -0.005), 0.005)
            let step = inputRate / outputRate * (1 + correction)
            for i in 0..<count {
                let base = Int(readPosition)
                guard base + 1 < writeIndex else {
                    (out + i).update(repeating: 0, count: count - i)
                    isPrimed = false
                    counts.dropouts += 1
                    return
                }
                let a = ring[base & (ring.count - 1)], b = ring[(base + 1) & (ring.count - 1)]
                out[i] = a + (b - a) * Float(readPosition - Double(base))
                readPosition += step
            }
        }
    }
}
