import AVFoundation
import AudioEngine
import Foundation
import Synchronization
import Testing

/// The reference tone rendered on a thread of its own, as Core Audio
/// renders it, while the main actor plays, replaces and stops its sounds
/// between blocks. The tone's other tests render on the main actor, one
/// side at a time; this gives the nightly Thread Sanitizer run
/// (`just test-tsan`) the two threads its orders and the sounds it keeps
/// for the render thread cross between.
@MainActor
struct ToneRenderThreadTests {
    private nonisolated static let blockFrames = 512
    private nonisolated static let blocks = 400

    /// Raised as the render thread ends. Relaxed: it orders nothing, so
    /// what the tone hands over is ordered by the tone alone.
    private final class Flag: Sendable {
        private let raised = Atomic<Bool>(false)

        var isRaised: Bool { raised.load(ordering: .relaxed) }

        func raise() { raised.store(true, ordering: .relaxed) }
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

        /// Renders the blocks and counts those it heard something in.
        func render() throws -> Int {
            guard
                let buffer = AVAudioPCMBuffer(
                    pcmFormat: engine.manualRenderingFormat,
                    frameCapacity: AVAudioFrameCount(blockFrames)),
                let mono = buffer.floatChannelData?[0]
            else { throw Failure.noBuffer }
            var heard = 0
            for _ in 0..<blocks {
                let status = try engine.renderOffline(AVAudioFrameCount(blockFrames), to: buffer)
                guard status == .success else { throw Failure.notRendered(status) }
                var frame = 0
                while frame < Int(buffer.frameLength), mono[frame] == 0 { frame += 1 }
                if frame < Int(buffer.frameLength) { heard += 1 }
            }
            return heard
        }
    }

    /// A tenth of a second of a sine at `hertz`: a sound short enough to
    /// end on its own now and then, between the main actor's changes.
    private static func sound(_ hertz: Double) -> [Float] {
        (0..<4_800).map { Float(0.5 * sin(2 * .pi * hertz * Double($0) / 48_000)) }
    }

    @Test func soundsHandedOverAsTheToneRendersOnItsOwnThreadAreHeard() async throws {
        // Arrange: the tone playing, so its engine runs before the thread
        let engine = AVAudioEngine()
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        try engine.enableManualRenderingMode(
            .offline, format: format, maximumFrameCount: AVAudioFrameCount(Self.blockFrames))
        let tone = ReferenceTone(engine: engine)
        let sounds = [Self.sound(220), Self.sound(330)]
        tone.play(sounds[0])
        let renderThread = RenderThreadEngine(engine)
        let rendering = Flag()
        let (ended, end) = AsyncStream<Result<Int, any Error>>.makeStream()

        // Act: the thread renders while the main actor plays a sound,
        // another and stops, by turns, between its own turns
        Thread {
            end.yield(Result { try renderThread.render() })
            rendering.raise()
            end.finish()
        }.start()
        var changes = 0
        while !rendering.isRaised {
            if changes % 3 == 2 { tone.stop() } else { tone.play(sounds[changes % 3]) }
            changes += 1
            await Task.yield()
        }
        var outcomes = ended.makeAsyncIterator()
        let heard = try #require(await outcomes.next()).get()

        // Assert
        #expect(heard > 0, "sound heard on the render thread")
        #expect(changes > 0, "sounds handed over as it rendered")
    }
}
