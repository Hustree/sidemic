import Foundation
import MicKit
import os

/// Takes audio from the network queue to the playout buffer and keeps the latest level for the meter.
final class Playout: @unchecked Sendable {
    let buffer = PlayoutBuffer()

    private struct Meter {
        var level = 0.0
        var isMuted = false
    }

    private let meter = OSAllocatedUnfairLock(initialState: Meter())

    /// 0 to 1, from the most recent packet.
    var level: Double { meter.withLock { $0.level } }

    func connectionStarted() {
        buffer.reset()
        meter.withLock { $0 = Meter() }
    }

    func connectionEnded() {
        meter.withLock { $0 = Meter() }
    }

    /// Returns the new muted value when it changes, otherwise nil.
    func receive(_ packet: AudioPacket) -> Bool? {
        buffer.write(packet.samples, sampleRate: Double(packet.sampleRate))
        let level = packet.isMuted ? 0 : Self.level(of: packet.samples)
        return meter.withLock { meter in
            meter.level = level
            guard meter.isMuted != packet.isMuted else { return nil }
            meter.isMuted = packet.isMuted
            return packet.isMuted
        }
    }

    /// Peak on a decibel scale: -50 dB and below is 0, -6 dB and above is 1.
    static func level(of samples: [Int16]) -> Double {
        let peak = samples.reduce(0) { max($0, abs(Int($1))) }
        guard peak > 0 else { return 0 }
        let decibels = 20 * log10(Double(peak) / 32768)
        return min(max((decibels + 50) / 44, 0), 1)
    }
}
