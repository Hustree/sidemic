import Foundation

/// About 10 ms of mono audio, ready to send.
struct CapturedBlock: Equatable {
    var sampleRate: UInt32
    var samples: [Int16]
    /// Loudness for the meter, 0 (silence) to 1 (full scale).
    var level: Float
}

/// Cuts a stream of float samples into 10 ms Int16 blocks.
struct SampleBlocker {
    let sampleRate: UInt32
    let blockSize: Int
    private var pending: [Float] = []

    init(sampleRate: Double) {
        self.sampleRate = UInt32(sampleRate.rounded())
        blockSize = max(1, Int(sampleRate.rounded()) / 100)
        pending.reserveCapacity(blockSize * 2)
    }

    mutating func append(_ samples: UnsafeBufferPointer<Float>) -> [CapturedBlock] {
        pending.append(contentsOf: samples)
        var blocks: [CapturedBlock] = []
        var start = 0
        while pending.count - start >= blockSize {
            let slice = pending[start..<start + blockSize]
            blocks.append(CapturedBlock(
                sampleRate: sampleRate, samples: slice.map(Self.int16), level: Self.level(slice)))
            start += blockSize
        }
        pending.removeFirst(start)
        return blocks
    }

    static func int16(_ sample: Float) -> Int16 {
        guard sample.isFinite else { return 0 }
        return Int16((min(max(sample, -1), 1) * 32767).rounded())
    }

    /// Root mean square on a decibel scale, from -60 dB to 0 dB.
    static func level<C: Collection>(_ samples: C) -> Float where C.Element == Float {
        guard !samples.isEmpty else { return 0 }
        let mean = samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)
        guard mean > 0, mean.isFinite else { return 0 }
        return min(max((10 * log10(mean) + 60) / 60, 0), 1)
    }
}
