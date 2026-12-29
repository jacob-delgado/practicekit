import AVFoundation
import Audio
import AudioEngine
import Foundation
import PracticeVocabulary
import Synchronization
import Testing

/// The song rendered on a thread of its own, as Core Audio renders it,
/// while the main actor changes it between blocks: seeks, the speed, the
/// loop and the takes' volume. The player's other tests render on the main
/// actor, one side at a time; this gives the nightly Thread Sanitizer run
/// (`just test-tsan`) the two threads that its control, halt and playhead
/// cross between.
@MainActor
struct RenderThreadTests {
    private static let sampleRate = 44_100.0
    private nonisolated static let blockFrames = 512
    private nonisolated static let blocks = 400

    /// Raised as the render thread ends. Relaxed: it orders nothing, so
    /// what the player hands over is ordered by the player alone.
    private final class Flag: Sendable {
        private let raised = Atomic<Bool>(false)

        var isRaised: Bool { raised.load(ordering: .relaxed) }

        func raise() { raised.store(true, ordering: .relaxed) }
    }

    private enum Failure: Error {
        case noBuffer
        case notRendered(AVAudioEngineManualRenderingStatus)
    }

    /// The player's engine, for the render thread alone. Safe to send: the
    /// main actor never uses the engine while the thread renders (the
    /// player's control, seeks and loop reach the render block, not the
    /// engine), and renders with it again only once the thread has said
    /// it ended.
    private final class RenderThreadEngine: @unchecked Sendable {
        private let engine: AVAudioEngine

        init(_ engine: AVAudioEngine) { self.engine = engine }

        /// Renders the blocks and counts those it heard something in.
        func render() throws -> Int {
            guard
                let buffer = AVAudioPCMBuffer(
                    pcmFormat: engine.manualRenderingFormat,
                    frameCapacity: AVAudioFrameCount(blockFrames)),
                let left = buffer.floatChannelData?[0]
            else { throw Failure.noBuffer }
            var heard = 0
            for _ in 0..<blocks {
                let status = try engine.renderOffline(AVAudioFrameCount(blockFrames), to: buffer)
                guard status == .success else { throw Failure.notRendered(status) }
                let samples = UnsafeBufferPointer(start: left, count: Int(buffer.frameLength))
                if samples.contains(where: { $0 != 0 }) { heard += 1 }
            }
            return heard
        }
    }

    /// Four seconds of an A in each stem.
    private static func tone() -> [Stem: AudioSamples] {
        let tone = (0..<Int(4 * sampleRate)).map {
            Float(0.5 * sin(2 * .pi * 440 * Double($0) / sampleRate))
        }
        var stems: [Stem: AudioSamples] = [:]
        for stem in Stem.allCases {
            stems[stem] = AudioSamples(channels: [tone, tone], sampleRate: sampleRate)
        }
        return stems
    }

    /// One of the changes a person makes as the song plays, by turns.
    private static func change(_ player: PracticePlayer, step: Int) {
        switch step % 4 {
        case 0: player.seek(toSeconds: Double(step % 12) * 0.25)
        case 1: player.speed = [0.5, 0.75, 1, 1.25][step / 4 % 4]
        case 2: player.loop = step % 8 == 2 ? nil : 22_050..<66_150
        default: player.takeVolume = Float(step % 3) / 2
        }
    }

    @Test func aSeekAfterTheSongRenderedOnItsOwnThreadIsTakenUp() async throws {
        // Arrange
        let engine = AVAudioEngine()
        let player = try PracticePlayer(stems: Self.tone(), engine: engine)
        player.play(fromSeconds: 0)
        let renderThread = RenderThreadEngine(engine)
        let rendering = Flag()
        let (ended, end) = AsyncStream<Result<Int, any Error>>.makeStream()

        // Act: the thread renders while the main actor changes the song
        // between its own turns, until the thread has ended; then a seek
        Thread {
            end.yield(Result { try renderThread.render() })
            rendering.raise()
            end.finish()
        }.start()
        var changes = 0
        while !rendering.isRaised {
            Self.change(player, step: changes)
            changes += 1
            await Task.yield()
        }
        var outcomes = ended.makeAsyncIterator()
        let heard = try #require(await outcomes.next()).get()
        player.loop = nil
        player.speed = 1
        player.seek(toSeconds: 3)
        _ = try player.renderOffline(frames: Self.blockFrames)

        // Assert
        #expect(heard > 0)
        #expect(changes > 0)
        #expect(player.position == 3 * 44_100 + Self.blockFrames)
        #expect(player.halt == nil)
    }
}
