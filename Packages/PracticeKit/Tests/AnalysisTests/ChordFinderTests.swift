import Analysis
import Audio
import Foundation
import Testing

struct ChordFinderTests {
    private static let rate = 22_050.0

    /// Chords (as MIDI notes, the first also played an octave lower by the
    /// bass) for `seconds` each, with plucked-string harmonics.
    private static func play(
        _ chords: [[Int]], seconds: Double = 2, cents: Double = 0
    )
        -> (harmony: AudioSamples, bass: AudioSamples)
    {
        var harmony: [Float] = []
        var bass: [Float] = []
        func tone(_ midi: Int, _ time: Double) -> Double {
            let pitch = 440 * pow(2, (Double(midi - 69) + cents / 100) / 12)
            return (1...4).reduce(0.0) { sum, harmonic in
                sum + sin(2 * .pi * pitch * Double(harmonic) * time) / Double(harmonic)
            }
        }
        for notes in chords {
            for index in 0..<Int(seconds * rate) {
                let time = Double(index) / rate
                harmony.append(Float(notes.reduce(0) { $0 + tone($1, time) } * 0.1))
                bass.append(notes.first.map { Float(tone($0 - 12, time) * 0.2) } ?? 0)
            }
        }
        return (
            AudioSamples(channels: [harmony], sampleRate: rate),
            AudioSamples(channels: [bass], sampleRate: rate)
        )
    }

    private static let cMajor = [60, 64, 67]
    private static let gMajor = [55, 59, 62]
    private static let aMinor = [57, 60, 64]
    private static let fMajor = [53, 57, 60]

    @Test func aProgressionIsFoundChordByChord() {
        // Arrange: C, G, Am, F, two seconds each, a beat every half second
        let song = Self.play([Self.cMajor, Self.gMajor, Self.aMinor, Self.fMajor])
        let beats = Array(stride(from: 0.0, to: 8, by: 0.5))

        // Act
        let chords = ChordFinder.find(harmony: song.harmony, bass: song.bass, beats: beats)

        // Assert
        #expect(chords.map(\.root) == [0, 7, 9, 5])
        #expect(chords.map(\.quality) == [.major, .major, .minor, .major])
        for (index, chord) in chords.enumerated() {
            #expect(abs(chord.start - Double(index) * 2) <= 0.5)
        }
    }

    @Test func aDominantSeventhIsTold() {
        // Arrange: G7 (G B D F)
        let song = Self.play([[55, 59, 62, 65]], seconds: 3)

        // Act
        let chords = ChordFinder.find(harmony: song.harmony, bass: song.bass)

        // Assert
        #expect(chords.map(\.root) == [7])
        #expect(chords.first?.quality == .dominant7)
    }

    @Test func withoutBeatsTheChordsStillChange() {
        // Arrange
        let song = Self.play([Self.aMinor, Self.fMajor])

        // Act
        let chords = ChordFinder.find(harmony: song.harmony, bass: song.bass)

        // Assert
        #expect(chords.map(\.root) == [9, 5])
    }

    @Test func aBandTunedFlatIsHeardAsWhatTheyPlayed() {
        // Arrange: G then C, a third of a semitone flat
        let song = Self.play([Self.gMajor, Self.cMajor], cents: -35)

        // Act
        let chords = ChordFinder.find(
            harmony: song.harmony, bass: song.bass, tuningOffset: -0.35)

        // Assert
        #expect(chords.map(\.root) == [7, 0])
    }

    @Test func theBassSettlesARootTheHarmonyLeavesOpen() {
        // Arrange: A C E over an A bass is Am; the same notes over a C bass
        // would be C6, which isn't guessed, so the bass decides Am against C
        let song = Self.play([Self.aMinor])

        // Act
        let chords = ChordFinder.find(harmony: song.harmony, bass: song.bass)

        // Assert
        #expect(chords.map(\.root) == [9])
        #expect(chords.first?.quality == .minor)
    }

    @Test func silenceHasNoChords() {
        // Act
        let chords = ChordFinder.find(
            harmony: AudioSamples(
                channels: [[Float](repeating: 0, count: 44_100)], sampleRate: Self.rate))

        // Assert
        #expect(chords.isEmpty)
    }
}
