import AudioEngine
import Foundation
import Testing
import Tuner

struct ScaleDemoTests {
    /// G major, G3 to G4.
    private static let major = [55, 57, 59, 60, 62, 64, 66, 67]
    private static let rate = 48_000.0

    /// The strength of `hertz` in `samples` (the Goertzel algorithm).
    private static func strength(of hertz: Double, in samples: ArraySlice<Float>) -> Double {
        let coefficient = 2 * cos(2 * Double.pi * hertz / rate)
        var (previous, beforeThat) = (0.0, 0.0)
        for sample in samples {
            let current = Double(sample) + coefficient * previous - beforeThat
            beforeThat = previous
            previous = current
        }
        return previous * previous + beforeThat * beforeThat - coefficient * previous * beforeThat
    }

    /// The strength of `hertz` in `samples` faded in and out (a Hann
    /// window), so a strong note a few hertz away leaks next to nothing
    /// into it.
    private static func strengthFaded(of hertz: Double, in samples: ArraySlice<Float>) -> Double {
        let count = Double(samples.count)
        let faded = samples.enumerated().map { offset, sample in
            sample * Float(0.5 - 0.5 * cos(2 * Double.pi * Double(offset) / count))
        }
        return strength(of: hertz, in: faded[...])
    }

    private static func hertz(_ midi: Double) -> Double { 440 * pow(2, (midi - 69) / 12) }

    @Test func upAndDownFillsWholeBarsOfFour() {
        // Act: eight notes up, seven down, at 80 BPM
        let seven = ScaleDemo.samples(
            scales: [Self.major], tempoBPM: 80, sampleRate: Self.rate, pitchOfA: .standard)
        let five = ScaleDemo.samples(
            scales: [[55, 58, 60, 62, 65, 67]], tempoBPM: 80, sampleRate: Self.rate,
            pitchOfA: .standard)

        // Assert: 15 beats rest out to 16, 11 to 12; at 80 BPM a beat is 36,000 frames
        #expect(seven.count == 16 * 36_000)
        #expect(five.count == 12 * 36_000)
    }

    @Test func eachBeatSoundsItsNoteUpAndBackDown() {
        // Act
        let samples = ScaleDemo.samples(
            scales: [Self.major], tempoBPM: 80, sampleRate: Self.rate, pitchOfA: .standard)

        // Assert: past each beat's click, its note rings far stronger than a
        // quarter tone beside it
        let beat = 36_000
        let played = Self.major + Self.major.reversed().dropFirst()
        for (index, note) in played.enumerated() {
            let ringing = samples[(index * beat + 2_400)..<(index * beat + beat / 2)]
            let pitch = Self.strength(of: Self.hertz(Double(note)), in: ringing)
            let beside = Self.strength(of: Self.hertz(Double(note) + 0.5), in: ringing)
            #expect(pitch > beside * 4, "beat \(index + 1), MIDI \(note)")
        }
    }

    /// A run's last note rings on through its bar's rest until the next
    /// run starts, as a note played would, rather than stopping half a
    /// beat in.
    @Test func aRunsLastNoteRingsUntilTheNextStarts() {
        // Arrange: G major, then A major, over G's drone, which sounds no A
        let aMajor = [57, 59, 61, 62, 64, 66, 68, 69]

        // Act
        let samples = ScaleDemo.samples(
            scales: [Self.major, aMajor], tempoBPM: 80, sampleRate: Self.rate,
            pitchOfA: .standard)

        // Assert: in beat 32's rest, just before the loop starts again, A
        // major's last note, A3, played on beat 31, still rings, far
        // louder than any A in the rest after G major
        let beat = 36_000
        let afterG = samples[(15 * beat + 20_000)..<(16 * beat - 3_000)]
        let afterA = samples[(31 * beat + 20_000)..<(32 * beat - 3_000)]
        #expect(
            Self.strengthFaded(of: Self.hertz(57), in: afterA) > Self.strengthFaded(
                of: Self.hertz(57), in: afterG) * 10)
    }

    @Test func itStaysWithinFullScale() {
        // Act
        let samples = ScaleDemo.samples(
            scales: [Self.major], tempoBPM: 120, sampleRate: Self.rate, pitchOfA: .standard)

        // Assert
        #expect((samples.map(abs).max() ?? 1) <= 0.9)
    }

    @Test func aSecondScaleStartsOnTheBarAfterTheFirst() {
        // Arrange: G major, then G Mixolydian, its F♯ lowered to F
        let mixolydian = [55, 57, 59, 60, 62, 64, 65, 67]

        // Act
        let samples = ScaleDemo.samples(
            scales: [Self.major, mixolydian], tempoBPM: 80, sampleRate: Self.rate,
            pitchOfA: .standard)

        // Assert: 32 beats; beat 7 of each sounds its own 7th
        let beat = 36_000
        #expect(samples.count == 32 * beat)
        let first = samples[(6 * beat + 2_400)..<(6 * beat + beat / 2)]
        let second = samples[(22 * beat + 2_400)..<(22 * beat + beat / 2)]
        #expect(
            Self.strength(of: Self.hertz(66), in: first) > Self.strength(
                of: Self.hertz(65), in: first) * 4)
        #expect(
            Self.strength(of: Self.hertz(65), in: second) > Self.strength(
                of: Self.hertz(66), in: second) * 4)
    }
}
