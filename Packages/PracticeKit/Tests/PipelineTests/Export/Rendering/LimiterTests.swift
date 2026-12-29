import Audio
import Foundation
import Pipeline
import Testing

struct LimiterTests {
    private static let rate = 44_100.0

    private static func tone(_ frequency: Double, amplitude: Float, seconds: Double = 2) -> [Float]
    {
        (0..<Int(rate * seconds)).map { index -> Float in
            let phase: Double = 2 * .pi * frequency * Double(index) / rate
            return amplitude * Float(sin(phase))
        }
    }

    private static func peak(_ samples: [Float]) -> Float { samples.map(abs).max() ?? 0 }

    @Test func theLimiterKeepsEverySampleUnderTheCeiling() {
        // Arrange
        let loud = AudioSamples(
            channels: [Self.tone(100, amplitude: 2), Self.tone(150, amplitude: 1.5)],
            sampleRate: Self.rate)

        // Act
        let limited = Limiter.limit(loud, ceiling: 0.94)

        // Assert
        #expect(limited.channels.allSatisfy { Self.peak($0) <= 0.94 })
        #expect(Self.peak(limited.channels[0]) > 0.9)
    }

    @Test func theLimiterLeavesQuietAudioAlone() {
        // Arrange
        let quiet = AudioSamples(channels: [Self.tone(100, amplitude: 0.5)], sampleRate: Self.rate)

        // Act
        let limited = Limiter.limit(quiet, ceiling: 0.94)

        // Assert
        #expect(limited.channels == quiet.channels)
    }
}
