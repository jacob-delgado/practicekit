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

    @Test func aMixIsMatchedToTheTargetLoudness() throws {
        // Act
        let mix = try MixRenderer.render(
            Self.stems(), storedGain: Decibels(0), variant: try Self.variant("drums+bass"),
            tuningOffset: nil, loudness: Loudness(-16))

        // Assert
        let measured = try #require(Loudness.integrated(of: mix))
        #expect(abs(measured.value + 16) < 0.5)
    }

    /// Stems loud enough together to pass full scale make a mix limited
    /// to -1 dBTP as ITU-R BS.1770 measures it, the ceiling Apple, Spotify
    /// and EBU R 128 recommend.
    @Test func aMixsTruePeakStaysUnderMinusOneDBTP() throws {
        // Act
        let mix = try MixRenderer.render(
            Self.stems(amplitude: 0.5), storedGain: Decibels(0),
            variant: try Self.variant("drums+bass+vocals (no guitar)"), tuningOffset: nil,
            loudness: nil)

        // Assert: at the ceiling, not under it
        let peak = try #require(TruePeak(of: mix))
        #expect(peak <= TruePeak(-1))
        #expect(peak.value > -1.1)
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

    /// The split mix's sides are mixes of their own: the band is limited
    /// on its side alone, and the guitar on the other plays as it was,
    /// never dipping with drums the balance control has faded out.
    @Test func eachSideOfTheSplitMixIsLimitedOnItsOwn() throws {
        // Arrange: a quiet guitar, and a band loud enough to pass the
        // ceiling
        var stems = Self.stems(amplitude: 0.5)
        let guitar = Self.tone(440, amplitude: 0.1)
        stems[.other] = AudioSamples(channels: [guitar, guitar], sampleRate: Self.rate)

        // Act
        let mix = try MixRenderer.render(
            stems, storedGain: Decibels(0),
            variant: try Self.variant("split - guitar L, band R"), tuningOffset: nil,
            loudness: nil)

        // Assert: the band limited, the guitar as it was
        let band = try #require(
            TruePeak(of: AudioSamples(channels: [mix.channels[1]], sampleRate: Self.rate)))
        #expect(band <= TruePeak(-1))
        #expect(zip(mix.channels[0], guitar).allSatisfy { abs($0 - $1) < 1e-6 })
    }

    /// Every other mix keeps one gain for both channels, so its stereo
    /// image holds: what turns one side down turns the other down with it.
    @Test func everyOtherMixKeepsOneGainForBothSides() throws {
        // Arrange: drums loud on the left, a tenth as loud on the right
        var stems = Self.stems()
        let loud = Self.tone(110, amplitude: 2)
        stems[.drums] = AudioSamples(
            channels: [loud, loud.map { $0 / 10 }], sampleRate: Self.rate)

        // Act
        let mix = try MixRenderer.render(
            stems, storedGain: Decibels(0), variant: try Self.variant("drums only"),
            tuningOffset: nil, loudness: nil)

        // Assert: the left limited, and the right still a tenth of it
        let peak = try #require(TruePeak(of: mix))
        #expect(peak <= TruePeak(-1))
        #expect(zip(mix.channels[0], mix.channels[1]).allSatisfy { abs($0 / 10 - $1) < 1e-6 })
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
