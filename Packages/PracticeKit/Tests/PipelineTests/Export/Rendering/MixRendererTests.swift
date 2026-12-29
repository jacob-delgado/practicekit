import Analysis
import Audio
import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Testing

struct MixRendererTests: MixRenderFixtures {
    @Test func aMixIsMatchedToTheTargetLoudness() throws {
        // Act
        let mix = try MixRenderer.render(
            Self.stems(), storedGain: Decibels(0), variant: try Self.variant("drums+bass"),
            tuningOffset: nil, loudness: Loudness(-16))

        // Assert
        let measured = try #require(Loudness.integrated(of: mix))
        #expect(abs(measured.value + 16) < 0.5)
    }

    /// A mix reaching the limiter louder than -14 LUFS, as a loud
    /// master's does with loudness matching off, is limited to -2 dBTP,
    /// as Spotify asks of a master that loud: an encoder overshoots more
    /// on dense, loud audio. Any other, to -1 dBTP as ITU-R BS.1770
    /// measures it. A tenth of a LU either side of -14 LUFS.
    @Test(arguments: [(-13.9, -2.0), (-14.1, -1.0)])
    func theCeilingFollowsTheMixsLoudnessAtMinusFourteenLUFS(
        loudness: Double, ceiling: Double
    ) throws {
        // Arrange: drums at `loudness`, their hits far over either ceiling
        var stems = Self.stems()
        let drums = Self.drums(hit: 1)
        let measured = try #require(Loudness.integrated(of: drums))
        stems[.drums] = Self.gained(drums, by: loudness - measured.value)

        // Act
        let mix = try MixRenderer.render(
            stems, storedGain: Decibels(0), variant: try Self.variant("drums only"),
            tuningOffset: nil, loudness: nil)

        // Assert: at its ceiling, not under it
        let peak = try #require(TruePeak(of: mix))
        #expect(peak <= TruePeak(ceiling))
        #expect(peak.value > ceiling - 0.1)
    }

    /// A loud mix matched down to -16 LUFS is limited to -1 dBTP, as
    /// every matched mix is: only a mix left at its own level, or a side
    /// of the split mix, measured on its own, can reach the limiter
    /// louder than -14 LUFS.
    @Test func aLoudMixMatchedDownIsLimitedToMinusOneDBTP() throws {
        // Arrange: drums at -10 LUFS, their hits far over either ceiling
        var stems = Self.stems()
        let drums = Self.drums(hit: 1)
        let measured = try #require(Loudness.integrated(of: drums))
        stems[.drums] = Self.gained(drums, by: -10 - measured.value)

        // Act
        let mix = try MixRenderer.render(
            stems, storedGain: Decibels(0), variant: try Self.variant("drums only"),
            tuningOffset: nil, loudness: Loudness(-16))

        // Assert: at -1 dBTP, not under it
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

    /// Each side of the split mix takes its ceiling from its own
    /// loudness, as it would measure in both speakers: the band side of
    /// a loud record, beside a quiet guitar, takes -2 dBTP, as the same
    /// band does in no guitar.
    @Test func eachSideOfTheSplitMixTakesTheCeilingOfItsOwnLoudness() throws {
        // Arrange: a band of drums alone at -12.5 LUFS, and a quiet guitar
        var stems = Self.stems(amplitude: 0)
        let drums = Self.drums(hit: 1)
        let measured = try #require(Loudness.integrated(of: drums))
        stems[.drums] = Self.gained(drums, by: -12.5 - measured.value)
        let guitar = Self.tone(440, amplitude: 0.01, seconds: 3)
        stems[.other] = AudioSamples(channels: [guitar, guitar], sampleRate: Self.rate)

        // Act
        let split = try MixRenderer.render(
            stems, storedGain: Decibels(0),
            variant: try Self.variant("split - guitar L, band R"), tuningOffset: nil,
            loudness: nil)
        let noGuitar = try MixRenderer.render(
            stems, storedGain: Decibels(0),
            variant: try Self.variant("drums+bass+vocals (no guitar)"), tuningOffset: nil,
            loudness: nil)

        // Assert: the band side at no guitar's -2 dBTP, the guitar as it was
        let band = try #require(
            TruePeak(of: AudioSamples(channels: [split.channels[1]], sampleRate: Self.rate)))
        let noGuitarPeak = try #require(TruePeak(of: noGuitar))
        #expect(band <= TruePeak(-2))
        #expect(abs(band.value - noGuitarPeak.value) < 0.01)
        #expect(zip(split.channels[0], guitar).allSatisfy { abs($0 - $1) < 1e-6 })
    }

    /// Matched to -16 LUFS as a whole, a split mix whose guitar is far
    /// quieter than its band has a band side louder than -14 LUFS on its
    /// own, which takes -2 dBTP, as dense, loud audio overshoots more
    /// when encoded; its guitar side, -1 dBTP.
    @Test func aSideMatchedPastMinusFourteenLUFSOnItsOwnTakesMinusTwoDBTP() throws {
        // Arrange: a band of drums alone, their hits about 13 dB over
        // their loudness, and a quiet guitar
        var stems = Self.stems(amplitude: 0)
        stems[.drums] = Self.drums(hit: 0.3)
        let guitar = Self.tone(440, amplitude: 0.01, seconds: 3)
        stems[.other] = AudioSamples(channels: [guitar, guitar], sampleRate: Self.rate)

        // Act
        let split = try MixRenderer.render(
            stems, storedGain: Decibels(0),
            variant: try Self.variant("split - guitar L, band R"), tuningOffset: nil,
            loudness: Loudness(-16))

        // Assert: the band side, louder than -14 LUFS, at -2 dBTP
        let bandSide = AudioSamples(
            channels: [split.channels[1], split.channels[1]], sampleRate: Self.rate)
        let bandLoudness = try #require(Loudness.integrated(of: bandSide))
        let band = try #require(TruePeak(of: bandSide))
        #expect(bandLoudness.value > -14)
        #expect(band <= TruePeak(-2))
        #expect(band.value > -2.1)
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
