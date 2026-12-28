import Synchronization

/// Hands samples from the audio input thread to the main actor without
/// locks or allocation: one writer, one reader, a fixed buffer. What does
/// not fit is dropped (never overwritten) and counted.
public final class SampleRing: @unchecked Sendable {
    // The writer only moves `written` and the reader only `consumed`, each
    // publishing with release and reading the other's with acquire, so each
    // slot has one owner at a time: that is why @unchecked Sendable is sound.
    private let storage: UnsafeMutableBufferPointer<Float>
    private let written = Atomic<Int>(0)
    private let consumed = Atomic<Int>(0)
    private let droppedCount = Atomic<Int>(0)

    /// A ring holding up to `capacity` samples.
    public init(capacity: Int) {
        storage = .allocate(capacity: max(capacity, 1))
        storage.initialize(repeating: 0)
    }

    deinit {
        storage.deallocate()
    }

    /// Samples dropped because the reader fell behind.
    public var dropped: Int { droppedCount.load(ordering: .relaxed) }

    /// Writes `count` samples from `source`, each `stride` apart (to take one
    /// channel of interleaved audio). Returns how many fit. Real-time safe.
    @discardableResult
    public func write(from source: UnsafePointer<Float>, count: Int, stride: Int = 1) -> Int {
        write(count: count) { source[$0 * stride] }
    }

    /// Writes the guitar's samples one input block holds, as `heard` reads
    /// them. Returns how many fit. Real-time safe.
    @discardableResult
    func write(_ heard: HeardInput) -> Int {
        write(count: heard.frames) { heard[$0] }
    }

    /// Writes `count` samples, each `sample(index)` gives. Returns how many
    /// fit. Real-time safe while `sample` is.
    private func write(count: Int, sample: (Int) -> Float) -> Int {
        let head = written.load(ordering: .relaxed)
        let free = storage.count - (head - consumed.load(ordering: .acquiring))
        let fitting = min(count, free)
        for index in 0..<fitting {
            storage[(head + index) % storage.count] = sample(index)
        }
        written.store(head + fitting, ordering: .releasing)
        if fitting < count { droppedCount.add(count - fitting, ordering: .relaxed) }
        return fitting
    }

    /// Writes `samples`; for tests and non-real-time callers.
    @discardableResult
    public func write(_ samples: [Float]) -> Int {
        samples.withUnsafeBufferPointer { buffer in
            guard let base = buffer.baseAddress else { return 0 }
            return write(from: base, count: buffer.count)
        }
    }

    /// Samples written since the ring was made: where the next write
    /// begins. The writer notes it to mark where fresh input starts.
    public var writtenCount: Int { written.load(ordering: .acquiring) }

    /// Frees, unread, what was written before `position` (a
    /// ``writtenCount`` the writer noted): the reader's, as ``read(_:)``
    /// is. Real-time safe.
    public func skip(to position: Int) {
        let tail = consumed.load(ordering: .relaxed)
        let head = written.load(ordering: .acquiring)
        let target = min(position, head)
        guard target > tail else { return }
        consumed.store(target, ordering: .releasing)
    }

    /// Hands everything written so far to `body`, in one or two pieces, and
    /// frees its room.
    public func read(_ body: (UnsafeBufferPointer<Float>) -> Void) {
        let tail = consumed.load(ordering: .relaxed)
        let head = written.load(ordering: .acquiring)
        guard head > tail else { return }
        let start = tail % storage.count
        let first = min(head - tail, storage.count - start)
        body(UnsafeBufferPointer(rebasing: storage[start..<start + first]))
        if head - tail > first {
            body(UnsafeBufferPointer(rebasing: storage[0..<(head - tail - first)]))
        }
        consumed.store(head, ordering: .releasing)
    }
}
