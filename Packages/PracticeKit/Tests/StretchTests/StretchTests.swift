import Audio
import Foundation
import Stretch
import Testing

struct StretchTests {
    private let sampleRate = 44_100.0

    private func sine(_ frequency: Double, seconds: Double) -> AudioSamples {
        let wave = (0..<Int(seconds * sampleRate)).map {
            Float(0.5 * sin(2 * .pi * frequency * Double($0) / sampleRate))
        }
        return AudioSamples(channels: [wave, wave], sampleRate: sampleRate)
    }

    /// The frequency of a steady tone, from its zero crossings in the middle
    /// half (away from the edges a stretcher fades in and out).
    private func frequency(of buffer: AudioSamples) -> Double {
        let samples = buffer.channels[0]
        let middle = samples[(samples.count / 4)..<(samples.count * 3 / 4)]
        let crossings = zip(middle, middle.dropFirst()).filter { $0 < 0 && $1 >= 0 }.count
        return Double(crossings) / (Double(middle.count) / sampleRate)
    }

    @Test(arguments: [0.75, 0.6, 1.0])
    func slowingDownLengthensTheAudioWithoutChangingPitch(speed: Double) {
        // Arrange
        let tone = sine(440, seconds: 2)

        // Act
        let slowed = TimeStretcher.render(tone, speed: speed, transpose: Semitones(0))

        // Assert
        #expect(slowed.frameCount == Int((Double(tone.frameCount) / speed).rounded()))
        #expect(abs(frequency(of: slowed) - 440) < 4)
    }

    @Test(arguments: [(12.0, 880.0), (-12.0, 220.0), (1.0, 466.16)])
    func transposingChangesPitchWithoutChangingLength(semitones: Double, expected: Double) {
        // Arrange
        let tone = sine(440, seconds: 2)

        // Act
        let shifted = TimeStretcher.render(tone, speed: 1, transpose: Semitones(semitones))

        // Assert
        #expect(shifted.frameCount == tone.frameCount)
        #expect(abs(frequency(of: shifted) - expected) < expected * 0.01)
    }

    @Test func streamingInSmallBlocksProducesTheStretchedTone() {
        // Arrange: the player's case, 512-frame blocks at 75% speed
        let tone = sine(440, seconds: 2)
        let stretcher = TimeStretcher(channels: 2, sampleRate: sampleRate)
        let block = 512
        let outputBlock = Int(Double(block) / 0.75)
        var output: [[Float]] = [[], []]

        // Act
        var start = 0
        while start + block <= tone.frameCount {
            let input = tone.channels.map { Array($0[start..<start + block]) }
            let produced = stretcher.process(input, outputFrames: outputBlock)
            for channel in 0..<2 { output[channel] += produced[channel] }
            start += block
        }

        // Assert
        let result = AudioSamples(channels: output, sampleRate: sampleRate)
        #expect(abs(frequency(of: result) - 440) < 4)
    }

    @Test(arguments: [1.0, 0.5, 1.5])
    func aJumpSoundsFromTheFirstBlockAtFullLevel(speed: Double) {
        // Arrange: a stretcher that has been playing silence
        let tone = sine(440, seconds: 1)
        let stretcher = TimeStretcher(channels: 2, sampleRate: sampleRate)
        let silence = [Float](repeating: 0, count: 8_192)
        _ = stretcher.process([silence, silence], outputFrames: 8_192)
        let ahead = stretcher.outputSeekLength(speed: speed)
        let next = Int(512 * speed)

        // Act: jump to the tone, then play one block
        stretcher.outputSeek(tone.channels.map { Array($0[0..<ahead]) })
        let block = stretcher.process(
            tone.channels.map { Array($0[ahead..<ahead + next]) }, outputFrames: 512)

        // Assert: the tone (0.5) at once, not the stretcher's delay in silence
        #expect((block[0].map(abs).max() ?? 0) > 0.3)
    }

    @Test func latencyIsReportedSoThePlayerCanAlignTheTransport() {
        // Arrange
        let stretcher = TimeStretcher(channels: 2, sampleRate: sampleRate)

        // Act
        let latency = stretcher.inputLatency + stretcher.outputLatency

        // Assert: a spectral stretcher delays by tens of milliseconds
        #expect(latency > 0)
        #expect(Double(latency) / sampleRate < 0.25)
    }
}
