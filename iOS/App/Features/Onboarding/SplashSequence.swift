import Foundation

/// One moment of the splash, worked out from the time alone: a microphone hears its first sound,
/// draws it as a voice on the grille, then what it heard streams across and leaves the name behind.
struct SplashFrame: Equatable {
    static let duration: TimeInterval = 1.7
    /// How long the stream of lit holes is, as a fraction of the wordmark.
    static let trail = 0.3
    /// Extra room between the stream and a new letter, as letters are not all one width.
    private static let gap = 0.08
    /// Tallest the voice gets above and below the centre line, in points.
    static let voiceHeight = 120.0
    static let streamHeight = 44.0

    var time: TimeInterval
    /// Leading edge of the stream, as a fraction of the wordmark's width. Nil before and after it.
    var head: Double?
    var letters: Int
    var isFinished: Bool

    /// Loudness over time: two syllables, then quiet.
    private static let voice: [(time: Double, level: Double)] = [
        (0.02, 0), (0.12, 0.8), (0.22, 0.35), (0.36, 1), (0.52, 0.6), (0.70, 0),
    ]
    /// How long the sound takes to reach the edge of the screen.
    private static let travel = 0.22
    /// Neighbouring columns differ, as they do in a drawn voice. Fixed, so every run looks the same.
    private static let grain = [1, 0.5, 0.8, 0.35, 0.95, 0.6, 0.4, 0.75, 0.55]
    private static let sweep = 0.95...1.62

    /// For letters of equal width.
    static func at(_ time: TimeInterval, letterCount: Int) -> SplashFrame {
        at(time, letterEnds: (0..<letterCount).map { Double($0 + 1) / Double(letterCount) })
    }

    /// `letterEnds` is the right edge of each letter as a fraction of the wordmark's width.
    static func at(_ time: TimeInterval, letterEnds: [Double]) -> SplashFrame {
        guard time < duration else {
            return SplashFrame(time: duration, head: nil, letters: letterEnds.count, isFinished: true)
        }
        var head: Double?
        var letters = 0
        if time >= sweep.lowerBound {
            let progress = min((time - sweep.lowerBound) / (sweep.upperBound - sweep.lowerBound), 1)
            let position = progress * (1 + trail + gap)
            // Whole letters only, and only once the stream has left them.
            letters = letterEnds.prefix { $0 <= position - trail - gap + 0.000_1 }.count
            if progress < 1 { head = position }
        }
        return SplashFrame(time: time, head: head, letters: letters, isFinished: false)
    }

    static func loudness(at time: TimeInterval) -> Double {
        for (from, to) in zip(voice, voice.dropFirst()) where time >= from.time && time < to.time {
            return from.level + (to.level - from.level) * (time - from.time) / (to.time - from.time)
        }
        return 0
    }

    /// Half height in points of the voice in a column. `offCentre` runs from 0 at the middle to 1 at the edge.
    func voiceReach(column: Int, offCentre: Double) -> Double {
        guard !isFinished else { return 0 }
        let heard = Self.loudness(at: time - offCentre * Self.travel)
        return heard * Self.grain(column) * (1 - 0.55 * min(offCentre, 1)) * Self.voiceHeight
    }

    /// Whether a hole is lit. `rise` is its distance from the centre line in points and
    /// `across` its place along the wordmark, 0 at the left edge and 1 at the right.
    func isLit(column: Int, offCentre: Double, rise: Double, across: Double) -> Bool {
        if rise < voiceReach(column: column, offCentre: offCentre) { return true }
        guard let head, across <= head, across > head - Self.trail else { return false }
        return rise <= Self.streamHeight * (0.4 + 0.6 * Self.grain(column))
    }

    /// Holes under letters that have appeared are cleared, so the name stands on plain surface.
    func isCleared(across: Double) -> Bool {
        if isFinished { return (-0.05...1.05).contains(across) }
        guard letters > 0 else { return false }
        let tail = head.map { $0 - Self.trail } ?? 1.05
        return across >= -0.05 && across <= min(tail, 1.05)
    }

    private static func grain(_ column: Int) -> Double { grain[abs(column) % grain.count] }
}
