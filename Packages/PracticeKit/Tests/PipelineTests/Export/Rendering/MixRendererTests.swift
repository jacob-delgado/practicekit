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

    /// Drums: a quiet low tone, and a 2 ms hit `hit` loud every half
    /// second from half a second in, for 3 s. The hits stand far over the
    /// drums' loudness, as a lightly compressed kit's do.
    private static func drums(hit: Float) -> AudioSamples {
        let halfSecond = Int(rate / 2)
        let wave = tone(110, amplitude: 0.1, seconds: 3).enumerated().map { index, sample in
            let sinceHit = index % halfSecond
            guard index >= halfSecond, sinceHit < Int(rate / 500) else { return sample }
            return sample + hit * Float(sin(2 * .pi * 1_000 * Double(sinceHit) / rate))
        }
        return AudioSamples(channels: [wave, wave], sampleRate: rate)
    }

    /// The gain, in decibels, `mix` gave `drums` (``drums(hit:)``), read
    /// off the tone before the first hit, which the limiter's look-ahead
    /// doesn't reach.
    private static func matchingGain(of drums: AudioSamples, in mix: AudioSamples) -> Double {
        let beforeHits = Int(rate * 0.4)
        let before = peak(Array(drums.channels[0][..<beforeHits]))
        return 20 * log10(Double(peak(Array(mix.channels[0][..<beforeHits])) / before))
    }

    /// `audio` `decibels` louder.
    private static func gained(_ audio: AudioSamples, by decibels: Double) -> AudioSamples {
        let factor = Float(pow(10, decibels / 20))
        return AudioSamples(
            channels: audio.channels.map { $0.map { $0 * factor } }, sampleRate: audio.sampleRate)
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
    /// every matched mix is: only a mix left at its own level can reach
    /// the limiter louder than -14 LUFS.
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

    /// Keeping a mix's hits within 3 dB of the ceiling only stops it
    /// being raised further: a mix under -16 LUFS whose hits stand more
    /// than 3 dB over the ceiling already is left as loud as it was, its
    /// hits limited, never turned down.
    @Test func aQuietMixIsNeverTurnedDownToKeepItsHitsCrisp() throws {
        // Arrange: drums at -20 LUFS, their hits near +4 dBTP
        var stems = Self.stems()
        let loud = Self.drums(hit: 3)
        let measured = try #require(Loudness.integrated(of: loud))
        let drums = Self.gained(loud, by: -20 - measured.value)
        stems[.drums] = drums

        // Act
        let mix = try MixRenderer.render(
            stems, storedGain: Decibels(0), variant: try Self.variant("drums only"),
            tuningOffset: nil, loudness: Loudness(-16))

        // Assert: as loud as it was, read off the tone before the first hit
        #expect(abs(Self.matchingGain(of: drums, in: mix)) < 0.01)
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
