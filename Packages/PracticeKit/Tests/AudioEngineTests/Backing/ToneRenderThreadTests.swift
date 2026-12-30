import AVFoundation
import AudioEngine
import Foundation
import Synchronization
import Testing

/// The reference tone rendered on a thread of its own, as Core Audio
/// renders it, while the main actor plays, replaces and stops its sounds
/// between blocks. The tone's other tests render on the main actor, one
/// side at a time; this gives the nightly Thread Sanitizer run
/// (`just test-tsan`) the two threads its orders cross between, and the
/// sounds the main actor makes, keeps for the render thread and frees,
/// each a new one, once the render thread has let it go.
///
/// The sanitizer reports an order or a sound crossing unordered. It
/// can't see a sound let go too soon: the render thread's voice holds
/// the samples too, so the last reference then drops there, which frees
/// on the render thread, a real-time fault, not a race. A debug build
/// stops there instead (`ToneSamples`), in this test or any of the
/// tone's. And a try-lock that succeeds orders the two threads as well,
/// so a clean run is evidence, not proof.
@MainActor
struct ToneRenderThreadTests {
    private nonisolated static let blockFrames = 512
    /// Blocks the thread renders at least: more, until ``handOvers``.
    private nonisolated static let blocks = 400
    /// Sounds and stops the main actor hands over while the thread
    /// renders, before the thread ends.
    private nonisolated static let handOvers = 200
    /// A block past the end of the first sound, a tenth of a second.
    private nonisolated static let pastFirstSound = 10

    /// A count one thread raises and the other reads. Relaxed: it orders
    /// nothing, so what the tone hands over is ordered by the tone alone.
    private final class Count: Sendable {
        private let count = Atomic<Int>(0)

        var value: Int { count.load(ordering: .relaxed) }

        func raise() { count.add(1, ordering: .relaxed) }
    }

    private enum Failure: Error {
        case noBuffer
        case notRendered(AVAudioEngineManualRenderingStatus)
    }

    /// The tone's engine, for the render thread alone. Safe to send: while
    /// the thread renders, the main actor reads only whether the engine
    /// runs and its output's latency, as the app does while Core Audio
    /// renders; the tone's sounds reach the render block, not the engine,
    /// which runs already, so no sound starts it.
    private final class RenderThreadEngine: @unchecked Sendable {
        private let engine: AVAudioEngine

        init(_ engine: AVAudioEngine) { self.engine = engine }

        /// Renders ``blocks`` blocks and on until `handed` reaches
        /// ``handOvers``, counting the blocks past ``pastFirstSound`` it
        /// heard something in.
        func render(until handed: Count) throws -> Int {
            guard
                let buffer = AVAudioPCMBuffer(
                    pcmFormat: engine.manualRenderingFormat,
                    frameCapacity: AVAudioFrameCount(blockFrames)),
                let mono = buffer.floatChannelData?[0]
            else { throw Failure.noBuffer }
            var (block, heard) = (0, 0)
            while block < blocks || handed.value < handOvers {
                let status = try engine.renderOffline(AVAudioFrameCount(blockFrames), to: buffer)
                guard status == .success else { throw Failure.notRendered(status) }
                var frame = 0
                while frame < Int(buffer.frameLength), mono[frame] == 0 { frame += 1 }
                if block >= pastFirstSound, frame < Int(buffer.frameLength) { heard += 1 }
                block += 1
            }
            return heard
        }
    }

    /// A tenth of a second of a sine at `hertz`: a sound short enough to
    /// end on its own now and then, between the main actor's changes.
    private static func sound(_ hertz: Double) -> [Float] {
        (0..<4_800).map { Float(0.5 * sin(2 * .pi * hertz * Double($0) / 48_000)) }
    }

    @Test(.timeLimit(.minutes(1)))
    func soundsHandedOverAsTheToneRendersOnItsOwnThreadAreHeard() async throws {
        // Arrange: the tone playing, so its engine runs before the thread
        let engine = AVAudioEngine()
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        try engine.enableManualRenderingMode(
            .offline, format: format, maximumFrameCount: AVAudioFrameCount(Self.blockFrames))
        let tone = ReferenceTone(engine: engine)
        tone.play(Self.sound(220))
        let renderThread = RenderThreadEngine(engine)
        let (handed, ended) = (Count(), Count())
        let (outcome, end) = AsyncStream<Result<Int, any Error>>.makeStream()

        // Act: the thread renders while the main actor plays two new
        // sounds and stops, by turns, between its own turns
        Thread {
            end.yield(Result { try renderThread.render(until: handed) })
            ended.raise()
            end.finish()
        }.start()
        while ended.value == 0 {
            let change = handed.value
            if change % 3 == 2 { tone.stop() } else { tone.play(Self.sound(220 + Double(change))) }
            handed.raise()
            await Task.yield()
        }
        var outcomes = outcome.makeAsyncIterator()
        let heard = try #require(await outcomes.next()).get()

        // Assert: heard past the first sound's end, so from sounds handed
        // over as the thread rendered
        #expect(heard > 0, "sounds handed over heard on the render thread")
        #expect(handed.value >= Self.handOvers, "handed over as it rendered")
    }
}
