import Audio
import AudioEngine
import Foundation
import Library
import Testing

struct PracticeRendererTests {
    private static let sampleRate = 44_100.0
    private static let block = 512

    /// A 440 Hz tone on the drums stem and silence on the rest, `seconds` long.
    private func renderer(seconds: Double = 2) throws -> PracticeRenderer {
        let frames = Int(seconds * Self.sampleRate)
        let tone = (0..<frames).map {
            Float(0.5 * sin(2 * .pi * 440 * Double($0) / Self.sampleRate))
        }
        let silence = [Float](repeating: 0, count: frames)
        var stems: [Stem: AudioSamples] = [:]
        for stem in Stem.allCases {
            let samples = stem == .drums ? tone : silence
            stems[stem] = AudioSamples(channels: [samples, samples], sampleRate: Self.sampleRate)
        }
        return try PracticeRenderer(stems: stems)
    }

    /// Renders `blocks` blocks and returns the peak output level.
    @discardableResult
    private func render(
        _ renderer: PracticeRenderer, _ control: PlaybackControl, blocks: Int
    )
        -> Float
    {
        var left = [Float](repeating: 0, count: Self.block)
        var right = [Float](repeating: 0, count: Self.block)
        var peak: Float = 0
        for _ in 0..<blocks {
            left.withUnsafeMutableBufferPointer { leftOut in
                right.withUnsafeMutableBufferPointer { rightOut in
                    renderer.render(
                        control, into: StereoDestination(left: leftOut, right: rightOut))
                }
            }
            peak = max(peak, left.map(abs).max() ?? 0, right.map(abs).max() ?? 0)
        }
        return peak
    }

    @Test func pausedRendersSilenceAndStaysPut() throws {
        // Arrange
        let renderer = try renderer()

        // Act
        let peak = render(renderer, PlaybackControl(), blocks: 10)

        // Assert
        #expect(peak == 0)
        #expect(renderer.position == 0)
    }

    @Test func playingAtNormalSpeedAdvancesOneFramePerFrame() throws {
        // Arrange
        let renderer = try renderer()
        var control = PlaybackControl()
        control.isPlaying = true

        // Act
        let peak = render(renderer, control, blocks: 20)

        // Assert
        #expect(renderer.position == 20 * Self.block)
        #expect(peak > 0.1)
    }

    @Test func halfSpeedAdvancesHalfAsFast() throws {
        // Arrange
        let renderer = try renderer()
        var control = PlaybackControl()
        control.isPlaying = true
        control.speed = 0.5

        // Act
        render(renderer, control, blocks: 20)

        // Assert
        #expect(renderer.position == 10 * Self.block)
    }

    @Test func eachTimeTheLoopWrapsAPassIsCounted() throws {
        // Arrange
        let renderer = try renderer()
        var control = PlaybackControl()
        control.isPlaying = true
        control.loop = 0..<2_048

        // Act: 20 blocks of 512 is five times around a 2048-frame loop
        render(renderer, control, blocks: 20)

        // Assert
        #expect(renderer.completedLoopPasses == 5)
        #expect(renderer.position < 2_048)
    }

    @Test func aLoopStopsAfterTheChosenNumberOfPasses() throws {
        // Arrange: a 2048-frame loop, to stop after 3 passes
        let renderer = try renderer()
        var control = PlaybackControl()
        control.isPlaying = true
        control.loop = 0..<2_048
        control.stopAfterPasses = 3

        // Act: 20 blocks of 512 would go five times around
        render(renderer, control, blocks: 20)
        let afterStopping = render(renderer, control, blocks: 2)

        // Assert: it stopped at the third pass and stays silent
        #expect(renderer.completedLoopPasses == 3)
        #expect(renderer.hasStoppedAfterPasses)
        #expect(afterStopping == 0)
    }

    @Test func changingTheLoopStartsCountingAgain() throws {
        // Arrange
        let renderer = try renderer()
        var control = PlaybackControl()
        control.isPlaying = true
        control.loop = 0..<2_048
        control.stopAfterPasses = 1
        render(renderer, control, blocks: 8)

        // Act
        control.loop = 0..<4_096
        render(renderer, control, blocks: 1)

        // Assert
        #expect(!renderer.hasStoppedAfterPasses)
        #expect(renderer.completedLoopPasses == 0)
    }

    @Test func mutingEveryStemRendersSilence() throws {
        // Arrange
        let renderer = try renderer()
        var control = PlaybackControl()
        control.isPlaying = true
        for stem in Stem.allCases { control.mix[stem].isMuted = true }

        // Act
        let peak = render(renderer, control, blocks: 20)

        // Assert
        #expect(peak == 0)
    }

    @Test func aSeekRequestMovesThePositionOnce() throws {
        // Arrange
        let renderer = try renderer()
        var control = PlaybackControl()
        control.isPlaying = true
        control.seek = SeekRequest(frame: 44_100, generation: 1)

        // Act: the same request seen on every block applies once
        render(renderer, control, blocks: 4)

        // Assert
        #expect(renderer.position == 44_100 + 4 * Self.block)
    }

    @Test func reachingTheEndOfTheSongStopsThePlayback() throws {
        // Arrange: a song shorter than what is rendered
        let renderer = try renderer(seconds: 0.1)
        var control = PlaybackControl()
        control.isPlaying = true

        // Act
        render(renderer, control, blocks: 20)

        // Assert
        #expect(renderer.hasReachedEnd)
        #expect(renderer.position == Int(0.1 * Self.sampleRate))
    }

    @Test func stemsOfDifferentLengthsAreRefused() {
        // Arrange
        var stems: [Stem: AudioSamples] = [:]
        for (index, stem) in Stem.allCases.enumerated() {
            let samples = [Float](repeating: 0, count: 100 + index)
            stems[stem] = AudioSamples(channels: [samples], sampleRate: Self.sampleRate)
        }

        // Act & Assert
        #expect(throws: PracticeRenderer.Failure.stemsDoNotMatch) {
            try PracticeRenderer(stems: stems)
        }
    }
}
