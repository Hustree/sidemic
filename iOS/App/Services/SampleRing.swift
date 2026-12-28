/// Fixed-size queue with exactly one writer (the audio thread) and one reader.
/// Writing never allocates or locks. When full, the newest samples are dropped.
final class SampleRing: @unchecked Sendable {
    private let capacity: Int
    private let storage: UnsafeMutablePointer<Float>
    private let written: OpaquePointer
    private let consumed: OpaquePointer

    init(capacity: Int) {
        precondition(capacity > 0 && capacity & (capacity - 1) == 0, "Capacity must be a power of two")
        self.capacity = capacity
        storage = .allocate(capacity: capacity)
        storage.initialize(repeating: 0, count: capacity)
        written = OpaquePointer(RingCounterCreate())
        consumed = OpaquePointer(RingCounterCreate())
    }

    deinit {
        storage.deallocate()
        RingCounterDestroy(UnsafeMutablePointer(written))
        RingCounterDestroy(UnsafeMutablePointer(consumed))
    }

    /// `stride` picks one channel out of interleaved audio.
    func write(_ samples: UnsafePointer<Float>, count: Int, stride: Int = 1) {
        let head = RingCounterLoad(UnsafeMutablePointer(written))
        let tail = RingCounterLoad(UnsafeMutablePointer(consumed))
        let n = min(count, capacity - Int(head - tail))
        var i = 0
        while i < n {
            storage[Int(truncatingIfNeeded: head &+ UInt64(i)) & (capacity - 1)] = samples[i * stride]
            i += 1
        }
        RingCounterStore(UnsafeMutablePointer(written), head &+ UInt64(n))
    }

    /// Returns how many samples were copied into `out`.
    func read(into out: UnsafeMutablePointer<Float>, max: Int) -> Int {
        let tail = RingCounterLoad(UnsafeMutablePointer(consumed))
        let head = RingCounterLoad(UnsafeMutablePointer(written))
        let n = min(max, Int(head - tail))
        for i in 0..<n {
            out[i] = storage[Int(truncatingIfNeeded: tail &+ UInt64(i)) & (capacity - 1)]
        }
        RingCounterStore(UnsafeMutablePointer(consumed), tail &+ UInt64(n))
        return n
    }
}
