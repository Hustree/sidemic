import Foundation
import MicKit

/// What one connection looked like, for the log.
struct SessionStats {
    private let started: TimeInterval
    private var lastPacket: TimeInterval?
    private var packets = 0
    private var longestWait = 0.0
    private var heardSound = false

    init(started: TimeInterval) { self.started = started }

    mutating func add(_ packet: AudioPacket, at now: TimeInterval) {
        if let lastPacket { longestWait = max(longestWait, now - lastPacket) }
        lastPacket = now
        packets += 1
        if !heardSound { heardSound = !packet.isMuted && packet.samples.contains { abs(Int($0)) > 100 } }
    }

    func summary(at now: TimeInterval, buffer: PlayoutBuffer.Stats) -> String {
        String(
            format: "%.1f s, %d packets, longest wait %.0f ms, %d dropouts, %d skips, sound: %@",
            locale: Locale(identifier: "en_US_POSIX"),
            now - started, packets, longestWait * 1000, buffer.dropouts, buffer.skips, heardSound ? "yes" : "no")
    }
}
