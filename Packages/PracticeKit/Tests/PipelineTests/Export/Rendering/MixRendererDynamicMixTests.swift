import Analysis
import Audio
import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Testing

/// How far a dynamic mix is matched: its hits pushed at most 3 dB past
/// the ceiling, for the limiter to take off, rather than flattened.
struct MixRendererDynamicMixTests: MixRenderFixtures {
    /// The loudness `drums` (``drums(hit:)``), at `level` LUFS, land at
    /// in drums only matched to -16 LUFS: its level and the gain read off
    /// the tone before the first hit.
    private static func landing(of drums: AudioSamples, at level: Double) throws -> Double {
        var stems = Self.stems()
        stems[.drums] = drums
        let mix = try MixRenderer.render(
            stems, storedGain: Decibels(0), variant: try Self.variant("drums only"),
            tuningOffset: nil, loudness: Loudness(-16))
        return level + matchingGain(of: drums, in: mix)
    }

    /// Matching a dynamic mix to -16 LUFS, as drums only from a lightly
    /// compressed record, pushes its peaks at most 3 dB past the ceiling,
    /// for the limiter to take off: the mix is left a little quieter,
    /// rather than its hits flattened.
    @Test func matchingPushesADynamicMixAtMostThreeDecibelsPastTheCeiling() throws {
        // Arrange: drums whose hits stand about 20 dB over their loudness
        var stems = Self.stems()
        let drums = Self.drums(hit: 1)
        stems[.drums] = drums
        let hits = try #require(TruePeak(of: drums))

        // Act
        let mix = try MixRenderer.render(
            stems, storedGain: Decibels(0), variant: try Self.variant("drums only"),
            tuningOffset: nil, loudness: Loudness(-16))

        // Assert: matching raised the hits 3 dB past -1 dBTP, as read off
        // the tone before the first, and the limiter took those 3 dB off
        let raised = hits.value + Self.matchingGain(of: drums, in: mix)
        let limited = try #require(TruePeak(of: mix))
        #expect(limited <= TruePeak(-1))
        #expect(limited.value > -1.1)
        #expect(raised - limited.value < 3.04)
        #expect(raised > 1.9)
    }

    /// A mix matched to a loudness over -14 LUFS takes the -2 dBTP
    /// ceiling from the loudness asked of it, for how far it is raised and
    /// for the limiter alike, even where its hits leave it short of that
    /// loudness: the limiter then takes at most 3 dB off them.
    @Test func aMixIsRaisedAndLimitedForOneCeiling() throws {
        // Arrange: drums whose hits stand about 20 dB over their loudness
        var stems = Self.stems()
        let drums = Self.drums(hit: 1)
        stems[.drums] = drums
        let hits = try #require(TruePeak(of: drums))

        // Act
        let mix = try MixRenderer.render(
            stems, storedGain: Decibels(0), variant: try Self.variant("drums only"),
            tuningOffset: nil, loudness: Loudness(-12))

        // Assert: raised 3 dB past -2 dBTP, and limited to it
        let raised = hits.value + Self.matchingGain(of: drums, in: mix)
        let limited = try #require(TruePeak(of: mix))
        #expect(limited <= TruePeak(-2))
        #expect(limited.value > -2.1)
        #expect(raised - limited.value < 3.04)
    }

    /// A mix whose peaks matching pushes less than 3 dB past the ceiling
    /// is matched in full.
    @Test func aMixWithinThreeDecibelsOfTheCeilingIsMatchedInFull() throws {
        // Arrange: drums whose hits stand about 16 dB over their loudness
        var stems = Self.stems()
        let drums = Self.drums(hit: 0.5)
        stems[.drums] = drums
        let measured = try #require(Loudness.integrated(of: drums))

        // Act
        let mix = try MixRenderer.render(
            stems, storedGain: Decibels(0), variant: try Self.variant("drums only"),
            tuningOffset: nil, loudness: Loudness(-16))

        // Assert: the gain, read off the tone before the first hit,
        // brings the drums to -16 LUFS
        #expect(abs(measured.value + Self.matchingGain(of: drums, in: mix) + 16) < 0.01)
    }

    /// A dynamic mix lands at one loudness wherever it starts: as loud as
    /// keeps its hits within 3 dB of the ceiling, turned down to it from
    /// under -16 LUFS as from over it.
    @Test func aDynamicMixLandsAtOneLoudnessWhereverItStarts() throws {
        // Arrange: drums whose hits stand about 24 dB over their loudness,
        // at -20 LUFS and at -15.9
        let loud = Self.drums(hit: 3)
        let measured = try #require(Loudness.integrated(of: loud))

        // Act
        let landed = try [-20.0, -15.9].map { level in
            try Self.landing(of: Self.gained(loud, by: level - measured.value), at: level)
        }

        // Assert: within a tenth of a LU, and short of -16 LUFS
        #expect(abs(landed[0] - landed[1]) < 0.1)
        #expect(landed[0] < -18)
    }

    /// Where a mix lands moves smoothly with its own level across the
    /// loudness asked: a tenth of a LU louder in lands no more than a
    /// tenth louder, never a few LU apart either side of -16 LUFS.
    @Test func whereAMixLandsStepsNoMoreThanItsOwnLevelAcrossMinusSixteenLUFS() throws {
        // Arrange: drums whose hits stand about 24 dB over their loudness,
        // a tenth of a LU apart from -16.2 to -15.8 LUFS
        let loud = Self.drums(hit: 3)
        let measured = try #require(Loudness.integrated(of: loud))
        let levels = [-16.2, -16.1, -16.0, -15.9, -15.8]

        // Act
        let landed = try levels.map { level in
            try Self.landing(of: Self.gained(loud, by: level - measured.value), at: level)
        }

        // Assert: each a tenth or less from the one before, and none quieter
        for (before, after) in zip(landed, landed.dropFirst()) {
            #expect(after - before < 0.11, "\(landed)")
            #expect(after - before > -0.01, "\(landed)")
        }
    }

    /// A loud mix whose hits stand far over its loudness, lowered to
    /// -16 LUFS, is lowered as far as keeps them within 3 dB of the
    /// ceiling too, rather than have the limiter flatten them.
    @Test func aLoudMixLoweredKeepsItsHitsWithinThreeDecibels() throws {
        // Arrange: drums at -10 LUFS, their hits about 24 dB over it
        var stems = Self.stems()
        let loud = Self.drums(hit: 3)
        let measured = try #require(Loudness.integrated(of: loud))
        let drums = Self.gained(loud, by: -10 - measured.value)
        stems[.drums] = drums
        let hits = try #require(TruePeak(of: drums))

        // Act
        let mix = try MixRenderer.render(
            stems, storedGain: Decibels(0), variant: try Self.variant("drums only"),
            tuningOffset: nil, loudness: Loudness(-16))

        // Assert: lowered to 3 dB past -1 dBTP, and the limiter took 3 dB
        let lowered = hits.value + Self.matchingGain(of: drums, in: mix)
        let limited = try #require(TruePeak(of: mix))
        #expect(limited <= TruePeak(-1))
        #expect(lowered - limited.value < 3.04)
    }

    /// One moment far louder than the rest of a mix, as a rimshot, a
    /// count-in's click or a separation's artifact, doesn't hold the whole
    /// mix down: matching goes by the peaks its loud moments reach, and
    /// the limiter takes the rest. Across the line between two 100 ms
    /// stretches, it is still one moment.
    @Test(arguments: [1.25, 1.199])
    func oneHitFarLouderThanTheRestDoesNotHoldAMixDown(rimshotSeconds: Double) throws {
        // Arrange: drums matched in full alone, and one hit 15 dB louder
        // than the others, mid-stretch or across two
        var wave = Self.drums(hit: 0.5).channels[0]
        let rimshot = Int(Self.rate * rimshotSeconds)
        for offset in 0..<Int(Self.rate / 500) {
            wave[rimshot + offset] += 3 * Float(sin(2 * .pi * 1_000 * Double(offset) / Self.rate))
        }
        let drums = AudioSamples(channels: [wave, wave], sampleRate: Self.rate)
        var stems = Self.stems()
        stems[.drums] = drums
        let measured = try #require(Loudness.integrated(of: drums))

        // Act
        let mix = try MixRenderer.render(
            stems, storedGain: Decibels(0), variant: try Self.variant("drums only"),
            tuningOffset: nil, loudness: Loudness(-16))

        // Assert: matched in full, the loud hit limited
        #expect(abs(measured.value + Self.matchingGain(of: drums, in: mix) + 16) < 0.01)
        let peak = try #require(TruePeak(of: mix))
        #expect(peak <= TruePeak(-1))
    }
}
