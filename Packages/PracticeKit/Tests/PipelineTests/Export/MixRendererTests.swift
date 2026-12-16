import Analysis
import Audio
import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Testing

struct MixRendererTests {
    private static let rate = 44_100.0

    private static func tone(_ frequency: Double, amplitude: Float, seconds: Double = 2) -> [Float]
    {
        (0..<Int(rate * seconds)).map { index -> Float in
            let phase: Double = 2 * .pi * frequency * Double(index) / rate
            return amplitude * Float(sin(phase))
        }
    }

    /// Each stem a different pitch, so a mix can be checked for which it holds.
    private static func stems(amplitude: Float = 0.1) -> [Stem: AudioSamples] {
        let pitches: [Stem: Double] = [.drums: 110, .bass: 220, .other: 440, .vocals: 880]
        return pitches.mapValues {
            let wave = tone($0, amplitude: amplitude)
            return AudioSamples(channels: [wave, wave], sampleRate: rate)
        }
    }

    private static func variant(_ name: String, speed: Double = 1) throws -> ExportVariant {
        try #require(
            ExportVariant.all(transpose: Semitones(0), speeds: [speed]).first {
                $0.recipe.name == name && $0.speed == speed
            })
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

    @Test func aMixIsMatchedToTheTargetLoudness() throws {
        // Act
        let mix = try MixRenderer.render(
            Self.stems(), storedGain: Decibels(0), variant: try Self.variant("drums+bass"),
            tuningOffset: nil, loudness: Loudness(-16))

        // Assert
        let measured = try #require(Loudness.integrated(of: mix))
        #expect(abs(measured.value + 16) < 0.5)
    }

    @Test func theSplitMixPutsTheGuitarLeftAndTheBandRight() throws {
        // Act
        let mix = try MixRenderer.render(
            Self.stems(), storedGain: Decibels(0),
            variant: try Self.variant("split - guitar L, band R"),
            tuningOffset: nil, loudness: nil)

        // Assert: left is exactly the guitar's tone; right holds the rest
        let guitar = Self.tone(440, amplitude: 0.1)
        #expect(zip(mix.channels[0], guitar).allSatisfy { abs($0 - $1) < 1e-6 })
        #expect(Self.peak(mix.channels[1]) > 0.2)
    }

    @Test func theStoredHeadroomIsUndone() throws {
        // Act: stems stored 6 dB down come back at their separated level
        let mix = try MixRenderer.render(
            Self.stems(amplitude: 0.05), storedGain: Decibels(-6.0206),
            variant: try Self.variant("guitar only"),
            tuningOffset: nil, loudness: nil)

        // Assert
        #expect(abs(Self.peak(mix.channels[0]) - 0.1) < 0.001)
    }

    @Test func aSlowedMixIsLongerByItsSpeed() throws {
        // Act
        let mix = try MixRenderer.render(
            Self.stems(), storedGain: Decibels(0),
            variant: try Self.variant("guitar only", speed: 0.75),
            tuningOffset: nil, loudness: nil)

        // Assert
        #expect(mix.frameCount == Int((2 * Self.rate / 0.75).rounded()))
    }

    /// Retuned to A = 440 Hz for the other players the mixes go to, past
    /// what a tuner calls in tune.
    @Test(arguments: [(0.02, 0.0), (0.07, -0.07), (-0.3, 0.3)])
    func aRecordingIsRetunedToA440PastWhatATunerCallsInTune(offset: Double, correction: Double) {
        // Act
        let applied = MixRenderer.retuningToA440(for: Semitones(offset))

        // Assert
        #expect(applied == Semitones(correction))
    }
}
