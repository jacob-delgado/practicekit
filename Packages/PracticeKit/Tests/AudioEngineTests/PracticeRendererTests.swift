import Audio
import AudioEngine
import Foundation
import Library
import PracticeVocabulary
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
        #expect(renderer.playhead().frame == 0)
    }

    @Test func playingAtNormalSpeedAdvancesOneFramePerFrame() throws {
        // Arrange
        let renderer = try renderer()
        var control = PlaybackControl()
        control.isPlaying = true

        // Act
        let peak = render(renderer, control, blocks: 20)

        // Assert
        #expect(renderer.playhead().frame == Double(20 * Self.block))
        #expect(peak > 0.1)
    }

    @Test func playingSoundsFromItsFirstBlock() throws {
        // Arrange
        let renderer = try renderer()
        var control = PlaybackControl()
        control.isPlaying = true

        // Act
        let peak = render(renderer, control, blocks: 1)

        // Assert: the tone (0.5), not the stretcher's delay in silence
        #expect(peak > 0.4)
    }

    @Test(arguments: [1.0, 0.5])
    func aJumpSoundsFromTheNextBlock(speed: Double) throws {
        // Arrange: playing for a while
        let renderer = try renderer()
        var control = PlaybackControl()
        control.isPlaying = true
        control.speed = speed
        render(renderer, control, blocks: 8)

        // Act
        control.seek = SeekRequest(frame: 44_100, generation: 1)
        let peak = render(renderer, control, blocks: 1)

        // Assert
        #expect(peak > 0.3)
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
        #expect(renderer.playhead().frame == Double(10 * Self.block))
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
        #expect(renderer.playhead().frame < 2_048)
    }

    @Test func aRestBetweenPassesTakesItsTimeInSilence() throws {
        // Arrange: a 512-frame loop with a second's rest after each pass
        let renderer = try renderer()
        var control = PlaybackControl()
        control.isPlaying = true
        control.loop = 0..<512
        control.loopRest = 44_100

        // Act: the pass, which leaves the stretcher about ten blocks late,
        // then 40 blocks well inside the rest
        render(renderer, control, blocks: 20)
        let peakResting = render(renderer, control, blocks: 40)
        // Assert: silent while resting (below -120 dB; the stretcher settles
        // to about -190 dB), and only the one pass so far
        #expect(peakResting < 1e-6)
        #expect(renderer.completedLoopPasses == 1)
    }

    @Test func aRestSlowsThePassesToTheirTimePlusTheRest() throws {
        // Arrange: a 2048-frame loop with a 2048-frame rest
        let renderer = try renderer()
        var control = PlaybackControl()
        control.isPlaying = true
        control.loop = 0..<2_048
        control.loopRest = 2_048

        // Act: 20 blocks of 512, two and a half rounds of loop and rest
        render(renderer, control, blocks: 20)

        // Assert: three passes, against five without the rest
        #expect(renderer.completedLoopPasses == 3)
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
        #expect(renderer.halt == .passesDone)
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
        #expect(renderer.halt == nil)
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

    @Test func focusingOnTheHighsTakesAwayALowTone() throws {
        // Arrange: the song is a 440 Hz tone at half scale.
        let renderer = try renderer()
        var control = PlaybackControl()
        control.isPlaying = true
        control.focus = .highs

        // Act: past the tone's sudden start, which has highs of its own.
        render(renderer, control, blocks: 20)
        let peak = render(renderer, control, blocks: 20)

        // Assert
        #expect(peak < 0.01)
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
        #expect(renderer.playhead().frame == Double(44_100 + 4 * Self.block))
    }

    @Test func reachingTheEndOfTheSongStopsThePlayback() throws {
        // Arrange: a song shorter than what is rendered
        let renderer = try renderer(seconds: 0.1)
        var control = PlaybackControl()
        control.isPlaying = true

        // Act
        render(renderer, control, blocks: 20)

        // Assert
        #expect(renderer.halt == .endOfSong)
        #expect(renderer.playhead().frame == (0.1 * Self.sampleRate).rounded(.down))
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

    @Test(arguments: [(0.0, 0.25), (8.0, 2.0), (-1.0, 0.25), (Double.nan, 1.0)])
    func aControlsSpeedPlaysAsTheNearestItCan(asked: Double, played: Double) throws {
        // Arrange: a control made without the player, which would clamp it
        let renderer = try renderer()
        var control = PlaybackControl()
        control.isPlaying = true
        control.speed = asked

        // Act
        render(renderer, control, blocks: 4)

        // Assert
        #expect(renderer.playhead().frame == Double(4 * Self.block) * played)
    }

    @Test func aControlHoldsNothingOnTheHeap() {
        // Arrange: the control the audio thread keeps from block to block
        let control = PlaybackControl.self

        // Act
        let plain = _isPOD(control)

        // Assert: copying or dropping one never allocates or frees memory
        #expect(plain)
    }

    @Test func aControlsLoopTooShortForItsClicksPlaysLonger() throws {
        // Arrange: ten frames looped, as no player would ask
        let renderer = try renderer()
        var control = PlaybackControl()
        control.isPlaying = true
        control.loop = 0..<10

        // Act: 2,048 frames
        render(renderer, control, blocks: 4)

        // Assert: one pass of the shortest loop, not two hundred of ten frames
        #expect(renderer.completedLoopPasses == 2_048 / PracticeRenderer.shortestLoop)
    }
}
