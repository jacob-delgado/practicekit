import AudioEngine
import Foundation
import Testing
import Tuner

struct ChordLoopTests {
    private static let rate = 48_000.0
    private static let beat = 36_000
    /// G Mixolydian's backing: G for two bars, then F over a G bass for two.
    private static let mixolydian = [
        ChordLoop.Chord(tonesMIDI: [55, 59, 62], bassMIDI: 43, bars: 2),
        ChordLoop.Chord(tonesMIDI: [53, 57, 60], bassMIDI: 43, bars: 2),
    ]

    /// The strength of `midi` in `samples` (the Goertzel algorithm).
    private static func strength(of midi: Double, in samples: ArraySlice<Float>) -> Double {
        let hertz = 440 * pow(2, (midi - 69) / 12)
        let coefficient = 2 * cos(2 * Double.pi * hertz / rate)
        var (previous, beforeThat) = (0.0, 0.0)
        for sample in samples {
            let current = Double(sample) + coefficient * previous - beforeThat
            beforeThat = previous
            previous = current
        }
        return previous * previous + beforeThat * beforeThat - coefficient * previous * beforeThat
    }

    /// Half a beat of `samples` just after `beat`'s click.
    private static func ringing(_ samples: [Float], beat index: Int) -> ArraySlice<Float> {
        samples[(index * beat + 2_400)..<(index * beat + beat / 2)]
    }

    @Test func theLoopIsItsChordsBars() {
        // Act
        let samples = ChordLoop.samples(
            chords: Self.mixolydian, tempoBPM: 80, sampleRate: Self.rate, pitchOfA: .standard)

        // Assert: four bars of four at 80 BPM
        #expect(samples.count == 16 * Self.beat)
    }

    @Test func eachChordSoundsInItsBars() {
        // Act
        let samples = ChordLoop.samples(
            chords: Self.mixolydian, tempoBPM: 80, sampleRate: Self.rate, pitchOfA: .standard)

        // Assert: bar 1 has G's B, not F's C; bar 3 has F's C, not G's B
        let first = Self.ringing(samples, beat: 0)
        let third = Self.ringing(samples, beat: 8)
        #expect(Self.strength(of: 59, in: first) > Self.strength(of: 60, in: first) * 4)
        #expect(Self.strength(of: 60, in: third) > Self.strength(of: 59, in: third) * 4)
    }

    @Test func theDroneSoundsUnderTheChords() {
        // Act
        let plain = ChordLoop.samples(
            chords: Self.mixolydian, tempoBPM: 80, sampleRate: Self.rate, pitchOfA: .standard)
        let droned = ChordLoop.samples(
            chords: Self.mixolydian, tempoBPM: 80, sampleRate: Self.rate, droneMIDI: 43,
            pitchOfA: .standard)

        // Assert: the drone's fifth, D3, which no chord or bass plays
        let fifth = 50.0
        #expect(
            Self.strength(of: fifth, in: Self.ringing(droned, beat: 9))
                > Self.strength(of: fifth, in: Self.ringing(plain, beat: 9)) * 4)
    }

    @Test func itStaysWithinFullScale() {
        // Act
        let samples = ChordLoop.samples(
            chords: Self.mixolydian, tempoBPM: 120, sampleRate: Self.rate, droneMIDI: 43,
            pitchOfA: .standard)

        // Assert
        #expect((samples.map(abs).max() ?? 1) <= 0.9)
    }

    /// At 80 BPM a bar is 144,000 frames: G holds frames 0 to 287,999, F/G
    /// the next 288,000, and the loop starts again at 576,000.
    @Test(arguments: [(0, 0), (287_999, 0), (288_000, 1), (575_999, 1), (576_000, 0)])
    func theChordSoundingFollowsTheBars(frame: Int, chord: Int) {
        // Act
        let index = ChordLoop.index(
            atFrame: frame, in: Self.mixolydian, tempoBPM: 80, sampleRate: Self.rate)

        // Assert
        #expect(index == chord)
    }

    @Test func noChordsSoundNone() {
        // Act & Assert
        #expect(ChordLoop.index(atFrame: 0, in: [], tempoBPM: 80, sampleRate: Self.rate) == nil)
    }
}
