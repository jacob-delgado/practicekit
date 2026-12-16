import Audio
import AudioEngine
import Foundation
import Library
import PracticeVocabulary
import Testing

/// Where the renderer says the song is heard, checked against where its
/// sound comes out.
struct HeardPositionTests {
    private static let sampleRate = 44_100.0
    private static let block = 512
    /// How far the playhead may be from the sound: 10 ms of song.
    private static let tolerance = 441.0

    /// Two seconds of silent stems but for a tone on the drums from frame
    /// `onset` on.
    private static func renderer(onset: Int) throws -> PracticeRenderer {
        let frames = Int(2 * sampleRate)
        let tone = (0..<frames).map { frame -> Float in
            frame < onset ? 0 : Float(0.5 * sin(2 * .pi * 440 * Double(frame) / sampleRate))
        }
        let silence = [Float](repeating: 0, count: frames)
        var stems: [Stem: AudioSamples] = [:]
        for stem in Stem.allCases {
            let samples = stem == .drums ? tone : silence
            stems[stem] = AudioSamples(channels: [samples, samples], sampleRate: sampleRate)
        }
        return try PracticeRenderer(stems: stems)
    }

    /// Renders `blocks` blocks under `control`; returns the left channel.
    @discardableResult
    private static func play(
        _ renderer: PracticeRenderer, _ control: PlaybackControl, blocks: Int
    ) -> [Float] {
        var left = [Float](repeating: 0, count: block)
        var right = [Float](repeating: 0, count: block)
        var output: [Float] = []
        for _ in 0..<blocks {
            left.withUnsafeMutableBufferPointer { leftOut in
                right.withUnsafeMutableBufferPointer { rightOut in
                    renderer.render(
                        control, into: StereoDestination(left: leftOut, right: rightOut))
                }
            }
            output += left
        }
        return output
    }

    /// The output frames where the tone reaches half its level after a
    /// tenth of a second of silence.
    private static func onsets(in output: [Float]) -> [Int] {
        var found: [Int] = []
        var quietFrames = 0
        var rising = false
        for (index, sample) in output.enumerated() {
            guard abs(sample) >= 0.01 else {
                quietFrames += 1
                continue
            }
            if quietFrames > 4_410 { rising = true }
            quietFrames = 0
            if rising, abs(sample) > 0.25 {
                found.append(index)
                rising = false
            }
        }
        return found
    }

    @Test(arguments: [1.0, 0.5, 1.5])
    func thePlayheadIsAtTheFrameComingOut(speed: Double) throws {
        // Arrange: the tone starts half a second into the song
        let renderer = try Self.renderer(onset: 22_050)
        var control = PlaybackControl()
        control.isPlaying = true
        control.speed = speed
        let blocks = Int(22_050 / speed) / Self.block + 20

        // Act
        let output = Self.play(renderer, control, blocks: blocks)

        // Assert: where the tone comes out, the playhead is at its start
        let heard = try #require(Self.onsets(in: output).first)
        let playhead = renderer.playhead(framesBehind: output.count - heard)
        #expect(abs(playhead.frame - 22_050) < Self.tolerance)
        #expect(playhead.rate == speed)
    }

    @Test func aLoopIsHeardWrappingWhenItsSoundWraps() throws {
        // Arrange: a half-second loop with the tone starting in its middle
        let renderer = try Self.renderer(onset: 22_050)
        var control = PlaybackControl()
        control.isPlaying = true
        control.loop = 11_025..<33_075
        control.seek = SeekRequest(frame: 11_025, generation: 1)

        // Act: two passes and a bit
        let output = Self.play(renderer, control, blocks: 100)

        // Assert: each time the tone comes out, the playhead is at its
        // start, and counts the passes heard
        let heard = Self.onsets(in: output)
        try #require(heard.count >= 2)
        let first = renderer.playhead(framesBehind: output.count - heard[0])
        let second = renderer.playhead(framesBehind: output.count - heard[1])
        #expect(abs(first.frame - 22_050) < Self.tolerance)
        #expect(abs(second.frame - 22_050) < Self.tolerance)
        #expect(first.completedPasses == 0)
        #expect(second.completedPasses == 1)
    }

    @Test func pausingHoldsThePlayheadWhereTheSoundStopped() throws {
        // Arrange
        let renderer = try Self.renderer(onset: 0)
        var control = PlaybackControl()
        control.isPlaying = true
        Self.play(renderer, control, blocks: 20)
        let playing = renderer.playhead()

        // Act
        control.isPlaying = false
        Self.play(renderer, control, blocks: 5)

        // Assert: on through the fade-out, then still
        let faded = (PracticeRenderer.fadeSeconds * Self.sampleRate).rounded(.down)
        #expect(renderer.playhead() == Playhead(frame: playing.frame + faded, rate: 0))
    }

    @Test func aListenerBehindTheOutputHearsThePauseUntilTheSoundResumes() throws {
        // Arrange: played, then paused
        let renderer = try Self.renderer(onset: 0)
        var control = PlaybackControl()
        control.isPlaying = true
        Self.play(renderer, control, blocks: 20)
        control.isPlaying = false
        Self.play(renderer, control, blocks: 5)
        let paused = renderer.playhead().frame

        // Act: one block after resuming
        control.isPlaying = true
        Self.play(renderer, control, blocks: 1)

        // Assert: two blocks behind, the pause; at the output, moving on
        #expect(renderer.playhead(framesBehind: 2 * Self.block).frame == paused)
        #expect(renderer.playhead().frame == paused + Double(Self.block))
    }

    @Test func aJumpIsHeardAtOnce() throws {
        // Arrange: playing from the start
        let renderer = try Self.renderer(onset: 0)
        var control = PlaybackControl()
        control.isPlaying = true
        Self.play(renderer, control, blocks: 20)

        // Act
        control.seek = SeekRequest(frame: 44_100, generation: 1)
        Self.play(renderer, control, blocks: 2)

        // Assert: from the first frame after the jump, the song moves on
        // from where it jumped to; just before it, the jump's frame
        #expect(renderer.playhead().frame == 44_100 + 2 * Double(Self.block))
        #expect(renderer.playhead(framesBehind: 4 * Self.block).frame == 44_100)
    }

    @Test func theEndOfTheSongIsHeardBeforePlaybackStops() throws {
        // Arrange: the tone plays the song's last tenth of a second
        let renderer = try Self.renderer(onset: 83_790)
        var control = PlaybackControl()
        control.isPlaying = true

        // Act: past the end of the two-second song
        let output = Self.play(renderer, control, blocks: 180)

        // Assert: the tone came out where the song has it, then playback
        // stopped with the playhead at the end
        let heard = try #require(Self.onsets(in: output).first)
        #expect(abs(Double(heard) - 83_790) < Self.tolerance)
        #expect(renderer.halt == .endOfSong)
        #expect(renderer.playhead().frame == 2 * Self.sampleRate)
    }
}
