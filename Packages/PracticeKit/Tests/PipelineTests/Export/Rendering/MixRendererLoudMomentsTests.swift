import Analysis
import Audio
import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Testing

/// How far a dynamic mix is matched goes by the peaks its loud moments
/// reach, a song's length of them: its loudest 1% set aside, so a
/// count-in or a few hotter hits don't hold it down, and a share, not a
/// count, so a slower copy of a mix is matched as the mix is.
struct MixRendererLoudMomentsTests {
    /// Lower than a song's rate, so minutes of drums render quickly; the
    /// rule is the same at any rate.
    private static let rate = 22_050.0

    /// Drums for `seconds`: a quiet low tone, and a 2 ms hit every
    /// `spacing` seconds from 0.55 s in, mid-way through a 100 ms
    /// stretch, `hit` loud, but those `louder` lists, by their number
    /// from 0, as loud as it gives.
    private static func drums(
        seconds: Double, hit: Float, spacing: Double = 0.5, louder: [Int: Float] = [:]
    ) -> AudioSamples {
        let frames = Int(rate * seconds)
        var wave = (0..<frames).map { Float(0.1 * sin(2 * .pi * 110 * Double($0) / rate)) }
        let hitFrames = Int(rate / 500)
        var number = 0
        while Int(((0.55 + Double(number) * spacing) * rate).rounded()) + hitFrames <= frames {
            let start = Int(((0.55 + Double(number) * spacing) * rate).rounded())
            let level = louder[number] ?? hit
            for offset in 0..<hitFrames {
                wave[start + offset] += level * Float(sin(2 * .pi * 1_000 * Double(offset) / rate))
            }
            number += 1
        }
        return AudioSamples(channels: [wave, wave], sampleRate: rate)
    }

    /// `drums` alone, matched to -16 LUFS.
    private static func matched(_ drums: AudioSamples) throws -> AudioSamples {
        let variant = try #require(
            ExportVariant.all(transpose: Semitones(0), speeds: [1]).first {
                $0.recipe.name == "drums only"
            })
        return try MixRenderer.render(
            [.drums: drums], storedGain: Decibels(0), variant: variant, tuningOffset: nil,
            loudness: Loudness(-16))
    }

    /// The gain, in decibels, `mix` gave `drums`, read off the tone before
    /// the first hit, which the limiter's look-ahead doesn't reach.
    private static func matchingGain(of drums: AudioSamples, in mix: AudioSamples) -> Double {
        let beforeHits = Int(rate * 0.4)
        let peak = { (samples: [Float]) in samples[..<beforeHits].map(abs).max() ?? 0 }
        return 20 * log10(Double(peak(mix.channels[0]) / peak(drums.channels[0])))
    }

    /// A count-in of four clicks louder than every hit of the song after
    /// doesn't hold the song down: it is matched as it would be without
    /// them, and the limiter takes the clicks.
    @Test func aCountInLouderThanTheSongDoesNotHoldItDown() throws {
        // Arrange: 45 s of drums whose hits stand about 20 dB over their
        // loudness, long enough that four moments are set aside, with
        // and without four clicks 6 dB louder first
        let clicks = Dictionary(uniqueKeysWithValues: (0..<4).map { ($0, Float(2)) })
        let counted = Self.drums(seconds: 45, hit: 1, louder: clicks)
        let plain = Self.drums(seconds: 45, hit: 1)
        let hits = try #require(TruePeak(of: plain))

        // Act
        let countedGain = Self.matchingGain(of: counted, in: try Self.matched(counted))
        let plainGain = Self.matchingGain(of: plain, in: try Self.matched(plain))

        // Assert: both raised as far as takes the song's hits 3 dB past
        // -1 dBTP
        #expect(abs(hits.value + plainGain - 2) < 0.1)
        #expect(abs(countedGain - plainGain) < 0.2)
    }

    /// A slower copy of a mix holds the same hits, further apart, so more
    /// of its 100 ms stretches: it is matched as the mix is, never from a
    /// different hit because it runs longer.
    @Test func aMixAndItsSlowerCopyAreMatchedAlike() throws {
        // Arrange: 30 s of drums whose hits stand about 20 dB over their
        // loudness, two of them hotter, and the same hits at 75% speed
        let hotter: [Int: Float] = [10: 1.26, 20: 1.12]
        let mix = Self.drums(seconds: 30, hit: 1, louder: hotter)
        let slower = Self.drums(seconds: 30 / 0.75, hit: 1, spacing: 0.5 / 0.75, louder: hotter)
        let hits = try #require(TruePeak(of: Self.drums(seconds: 1, hit: 1)))

        // Act
        let mixGain = Self.matchingGain(of: mix, in: try Self.matched(mix))
        let slowerGain = Self.matchingGain(of: slower, in: try Self.matched(slower))

        // Assert: both raised as far as takes the hits that aren't hotter
        // 3 dB past -1 dBTP
        #expect(abs(hits.value + mixGain - 2) < 0.1)
        #expect(abs(mixGain - slowerGain) < 0.2)
    }

    /// The loudest 1% of a mix's 100 ms stretches are set aside: in a
    /// 30 s mix, three. Two hits 6 dB over the rest are set aside, and
    /// the mix is matched in full; four are the mix's own loud moments,
    /// and hold it down: the share is over 0.67% and under 1.33%.
    @Test(arguments: [(2, -0.01...0.01), (4, 1.0...6.0)])
    func aMixsLoudestOnePercentIsSetAside(louderHits: Int, short: ClosedRange<Double>) throws {
        // Arrange: 30 s of drums matched in full alone, and every 15th
        // hit, as many as `louderHits`, 6 dB louder
        let louder = Dictionary(
            uniqueKeysWithValues: (0..<louderHits).map { (10 + 15 * $0, Float(1)) })
        let drums = Self.drums(seconds: 30, hit: 0.5, louder: louder)
        let measured = try #require(Loudness.integrated(of: drums))

        // Act
        let mix = try Self.matched(drums)

        // Assert: how far under -16 LUFS the gain leaves the drums
        #expect(short.contains(-16 - measured.value - Self.matchingGain(of: drums, in: mix)))
    }

    /// Where the share set aside falls between two moments, the peak is
    /// read between them, in decibels: in 15 s, one and a half moments
    /// are set aside, so with two hits 6 dB over the rest the mix is held
    /// down halfway between where one such hit and three hold it.
    @Test func thePeakIsReadBetweenTheMomentsEitherSideOfTheShare() throws {
        // Arrange: 15 s of drums whose hits stand about 20 dB over their
        // loudness, with one, two and three hits 6 dB louder
        let drums = (1...3).map { count in
            let louder = (0..<count).map { (2 + 8 * $0, Float(2)) }
            return Self.drums(
                seconds: 15, hit: 1, louder: Dictionary(uniqueKeysWithValues: louder))
        }

        // Act
        let gains = try drums.map { Self.matchingGain(of: $0, in: try Self.matched($0)) }

        // Assert: one louder hit set aside, three holding the mix down,
        // and two halfway between
        #expect(gains[0] - gains[2] > 4)
        #expect(abs(gains[1] - (gains[0] + gains[2]) / 2) < 0.2)
    }

    /// A fill in a long silence, as a stem that plays a few bars of a
    /// song, is matched by its own hits: the share set aside is of the
    /// stretches that sound, so its hits aren't all set aside, and the
    /// limiter takes at most 3 dB off them.
    @Test func aFillInALongSilenceKeepsItsHitsWithinThreeDecibels() throws {
        // Arrange: 3 s of drums whose hits stand about 20 dB over their
        // loudness, after 57 s of silence
        let silence = [Float](repeating: 0, count: Int(Self.rate * 57))
        let wave = silence + Self.drums(seconds: 3, hit: 1).channels[0]
        let stem = AudioSamples(channels: [wave, wave], sampleRate: Self.rate)
        let hits = try #require(TruePeak(of: stem))

        // Act
        let mix = try Self.matched(stem)

        // Assert: the hits raised, as read off the fill's tone before its
        // first, at most 3 dB past where the limiter left them
        let beforeHits = silence.count..<(silence.count + Int(Self.rate * 0.4))
        let peak = { (samples: [Float]) in beforeHits.map { abs(samples[$0]) }.max() ?? 0 }
        let gain = 20 * log10(Double(peak(mix.channels[0]) / peak(stem.channels[0])))
        let limited = try #require(TruePeak(of: mix))
        #expect(hits.value + gain - limited.value < 3.05)
        #expect(gain > 1)
    }
}
