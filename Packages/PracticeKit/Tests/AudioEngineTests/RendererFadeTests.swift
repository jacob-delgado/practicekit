import Audio
import AudioEngine
import Foundation
import Library
import PracticeVocabulary
import Testing

/// Starting, stopping and jumping never click: the sound never steps from
/// one sample to the next by more than a steady tone moves.
struct RendererFadeTests {
    private static let sampleRate = 44_100.0
    private static let block = 512
    /// The most a 440 Hz tone at 0.5 moves in a sample is about 0.031; a
    /// stop or start mid-wave steps by up to 0.5.
    private static let smoothStep: Float = 0.05

    /// Two seconds of a 440 Hz tone at 0.5 on the drums.
    private static func renderer() throws -> PracticeRenderer {
        let frames = Int(2 * sampleRate)
        let tone = (0..<frames).map { Float(0.5 * sin(2 * .pi * 440 * Double($0) / sampleRate)) }
        let silence = [Float](repeating: 0, count: frames)
        var stems: [Stem: AudioSamples] = [:]
        for stem in Stem.allCases {
            let samples = stem == .drums ? tone : silence
            stems[stem] = AudioSamples(channels: [samples, samples], sampleRate: sampleRate)
        }
        return try PracticeRenderer(stems: stems)
    }

    /// Renders `blocks` blocks under `control`; returns the left channel.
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

    /// The largest change from one sample to the next.
    private static func largestStep(_ output: [Float]) -> Float {
        zip(output, output.dropFirst()).map { abs($1 - $0) }.max() ?? 0
    }

    @Test func startingFadesIn() throws {
        // Arrange: set mid-wave, paused
        let renderer = try Self.renderer()
        var control = PlaybackControl()
        control.seek = SeekRequest(frame: 44_125, generation: 1)
        let before = Self.play(renderer, control, blocks: 1)

        // Act
        control.isPlaying = true
        let after = Self.play(renderer, control, blocks: 2)

        // Assert
        #expect(Self.largestStep(before + after) < Self.smoothStep)
        #expect((after.map(abs).max() ?? 0) > 0.4)
    }

    @Test func pausingFadesOutInsteadOfStoppingDead() throws {
        // Arrange
        let renderer = try Self.renderer()
        var control = PlaybackControl()
        control.isPlaying = true
        let playing = Self.play(renderer, control, blocks: 10)

        // Act
        control.isPlaying = false
        let paused = Self.play(renderer, control, blocks: 2)

        // Assert: smooth, and silent within the first block
        #expect(Self.largestStep(playing + paused) < Self.smoothStep)
        #expect(paused.suffix(Self.block).allSatisfy { $0 == 0 })
    }

    @Test func resumingFadesIn() throws {
        // Arrange: played, then paused
        let renderer = try Self.renderer()
        var control = PlaybackControl()
        control.isPlaying = true
        _ = Self.play(renderer, control, blocks: 10)
        control.isPlaying = false
        let paused = Self.play(renderer, control, blocks: 4)

        // Act
        control.isPlaying = true
        let resumed = Self.play(renderer, control, blocks: 2)

        // Assert
        #expect(Self.largestStep(paused.suffix(Self.block) + resumed) < Self.smoothStep)
    }

    @Test func aJumpCrossfades() throws {
        // Arrange: playing, about to jump to the tone at another phase
        let renderer = try Self.renderer()
        var control = PlaybackControl()
        control.isPlaying = true
        let before = Self.play(renderer, control, blocks: 10)

        // Act
        control.seek = SeekRequest(frame: 44_125, generation: 1)
        let after = Self.play(renderer, control, blocks: 2)

        // Assert
        #expect(Self.largestStep(before + after) < Self.smoothStep)
    }
}
