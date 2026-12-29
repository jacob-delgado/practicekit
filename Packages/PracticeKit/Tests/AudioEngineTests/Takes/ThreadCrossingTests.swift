import AudioEngine
import Foundation
import Synchronization
import Testing

/// What crosses from an audio thread to the main actor, by its atomics or
/// its try-lock, with each side on a thread of its own, as the app runs
/// them. Each type's other tests run one side at a time; these give the
/// nightly Thread Sanitizer run (`just test-tsan`) the two threads its
/// comments' claims are about. The tests' own flags and counts are
/// relaxed, so they order nothing for the sanitizer: what the type under
/// test hands over is ordered by the type alone.
@MainActor
struct ThreadCrossingTests {
    /// A flag one side raises and the other reads.
    private final class Flag: Sendable {
        private let raised = Atomic<Bool>(false)

        var isRaised: Bool { raised.load(ordering: .relaxed) }

        func raise() { raised.store(true, ordering: .relaxed) }
    }

    /// How many times the main actor has read the ring.
    private final class Reads: Sendable {
        private let count = Atomic<Int>(0)

        var done: Int { count.load(ordering: .relaxed) }

        func add() { count.add(1, ordering: .relaxed) }
    }

    /// Where each value handed over was let go: off the main thread, the
    /// audio thread let go of the last reference, which Handoff rules out.
    private final class Releases: Sendable {
        private let offMainThread = Atomic<Int>(0)

        var offTheMainThread: Int { offMainThread.load(ordering: .relaxed) }

        func letGo() {
            if !Thread.isMainThread { offMainThread.add(1, ordering: .relaxed) }
        }
    }

    private final class Box: Sendable {
        private let releases: Releases

        init(_ releases: Releases) { self.releases = releases }

        deinit { releases.letGo() }
    }

    private static let capacity = 256
    private nonisolated static let blockSize = 64
    private nonisolated static let blocksBetweenReads = 8

    /// The input's side, on a thread of its own: blocks of samples
    /// counting up, eight to a read, twice what the ring holds, so a read
    /// that comes late finds it full. It says how many of each block fit.
    private nonisolated static func write(
        _ blocks: Int, to ring: SampleRing, readsSoFar reads: Reads, finished: Flag
    ) async -> [Int] {
        await withCheckedContinuation { written in
            Thread {
                var fitted: [Int] = []
                for block in 0..<blocks {
                    let samples = (0..<blockSize).map { Float(block * blockSize + $0) }
                    fitted.append(ring.write(samples))
                    if block % blocksBetweenReads == blocksBetweenReads - 1 {
                        let readsBefore = reads.done
                        while reads.done == readsBefore { sched_yield() }
                    }
                }
                finished.raise()
                written.resume(returning: fitted)
            }.start()
        }
    }

    /// What `ring` holds, read a sample at a time by subscript, which is
    /// compiled here, where the Thread Sanitizer sees each read. A copy
    /// or an iterator runs the standard library's own code, which isn't
    /// instrumented, and would hide a race.
    private static func read(_ ring: SampleRing, into read: inout [Float]) {
        ring.read { samples in
            for index in samples.indices { read.append(samples[index]) }
        }
    }

    /// The render's side, on a thread of its own: once a callback, it
    /// takes what was handed over and holds it through the callback,
    /// until told to stop. It says how many callbacks took a value.
    private nonisolated static func takeEachCallback(
        from handoff: Handoff<Box>, until stop: Flag
    ) async -> Int {
        await withCheckedContinuation { stopped in
            Thread {
                var took = 0
                while !stop.isRaised {
                    guard let held = handoff.take() else { continue }
                    took += 1
                    withExtendedLifetime(held) { _ = sched_yield() }
                }
                stopped.resume(returning: took)
            }.start()
        }
    }

    @Test func samplesWrittenOnTheInputsThreadAreReadInOrderOnTheMainActor() async {
        // Arrange
        let ring = SampleRing(capacity: Self.capacity)
        let reads = Reads()
        let finished = Flag()
        let blocks = 400

        // Act: written on a thread of its own while the main actor reads
        async let fitted = Self.write(blocks, to: ring, readsSoFar: reads, finished: finished)
        var read: [Float] = []
        while !finished.isRaised {
            Self.read(ring, into: &read)
            reads.add()
            await Task.yield()
        }
        let kept = await fitted
        // What's left, once the writer has returned: its flag is relaxed,
        // so the ring's last write may not show yet when the flag does.
        Self.read(ring, into: &read)

        // Assert: what fit of each block, in order, and the rest dropped
        let expected = kept.enumerated().flatMap { block, count in
            (0..<count).map { Float(block * Self.blockSize + $0) }
        }
        #expect(read.count > Self.capacity, "the ring wrapped")
        #expect(read == expected)
        #expect(ring.dropped == blocks * Self.blockSize - kept.reduce(0, +))
    }

    @Test func aValueTakenOnTheRendersThreadIsLetGoOnlyOnTheMainActor() async {
        // Arrange
        let handoff = Handoff<Box>()
        let releases = Releases()
        let stop = Flag()

        // Act: handed over again and again while a render takes each turn
        async let took = Self.takeEachCallback(from: handoff, until: stop)
        for _ in 0..<2_000 {
            handoff.hand(Box(releases))
            await Task.yield()
        }
        stop.raise()
        let callbacksThatTook = await took
        handoff.hand(nil)

        // Assert
        #expect(callbacksThatTook > 0)
        #expect(releases.offTheMainThread == 0)
    }
}
