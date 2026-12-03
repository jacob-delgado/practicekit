import Analysis
import Audio
import Foundation
import Testing

struct KeyFinderTests {
    private static let rate = 22_050.0

    /// Triads (as semitones above middle C's octave) held two seconds each.
    private static func progression(_ chords: [[Int]]) -> AudioSamples {
        let samples = chords.flatMap { chord in
            (0..<Int(2 * rate)).map { index -> Float in
                let time = Double(index) / rate
                return Float(
                    chord.reduce(0) { sum, note in
                        sum + 0.12 * sin(2 * .pi * 261.63 * pow(2, Double(note) / 12) * time)
                    })
            }
        }
        return AudioSamples(channels: [samples], sampleRate: rate)
    }

    @Test func gCDGIsInGMajor() throws {
        // Arrange: G, C, D, G and again
        let chordG = [7, 11, 14], chordC = [0, 4, 7], chordD = [2, 6, 9]

        // Act
        let key = try #require(
            KeyFinder.estimate(
                Self.progression([chordG, chordC, chordD, chordG, chordG, chordC, chordD, chordG])))

        // Assert
        #expect(key.tonic == 7 && !key.isMinor)
    }

    @Test func amDmEAmIsInAMinor() throws {
        // Arrange: Am, Dm, E, Am, twice
        let chordAm = [9, 12, 16], chordDm = [2, 5, 9], chordE = [4, 8, 11]

        // Act
        let key = try #require(
            KeyFinder.estimate(
                Self.progression([
                    chordAm, chordDm, chordE, chordAm, chordAm, chordDm, chordE, chordAm,
                ])))

        // Assert
        #expect(key.tonic == 9 && key.isMinor)
    }

    @Test func silenceHasNoKey() {
        // Act & Assert
        let silence = AudioSamples(
            channels: [[Float](repeating: 0, count: 44_100 * 4)], sampleRate: 22_050)
        #expect(KeyFinder.estimate(silence) == nil)
    }
}
