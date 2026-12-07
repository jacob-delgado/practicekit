import Analysis
import Audio
import Foundation
import Testing

struct NoteRollTests {
    private static let rate = 44_100.0

    /// `notes` (MIDI numbers) played together for `seconds` each, one group
    /// after another, each note with harmonics like a plucked string's.
    private static func play(
        _ groups: [[Int]], seconds: Double = 1, cents: Double = 0,
        fundamental: Double = 1
    ) -> AudioSamples {
        var wave: [Float] = []
        for notes in groups {
            let count = Int(seconds * rate)
            wave += (0..<count).map { index in
                let time = Double(index) / rate
                var sample = 0.0
                for midi in notes {
                    let pitch = 440 * pow(2, (Double(midi - 69) + cents / 100) / 12)
                    for harmonic in 1...6 {
                        let weight = harmonic == 1 ? fundamental : 1 / Double(harmonic)
                        sample += weight * sin(2 * .pi * pitch * Double(harmonic) * time)
                    }
                }
                return Float(sample * 0.15)
            }
        }
        return AudioSamples(channels: [wave], sampleRate: rate)
    }

    @Test func aRollMadeOfNotesSaysWhatSoundsWhen() {
        // Arrange
        let low = NoteRoll.Note(midi: 43, start: 0, end: 1, strength: 1)
        let high = NoteRoll.Note(midi: 62, start: 0.5, end: 2, strength: 0.5)

        // Act
        let roll = NoteRoll(notes: [low, high])

        // Assert
        #expect(roll.notes(at: 0.75) == [low, high])
        #expect(roll.notes(at: 1.5) == [high])
        #expect(roll.range == 43...62)
    }

    @Test func aRollMadeOfNotesKeepsThemByStartTime() {
        // Arrange
        let later = NoteRoll.Note(midi: 50, start: 2, end: 3, strength: 1)
        let sooner = NoteRoll.Note(midi: 55, start: 1, end: 2, strength: 1)

        // Act
        let roll = NoteRoll(notes: [later, sooner])

        // Assert
        #expect(roll.notes == [sooner, later])
    }

    @Test func aNoteThenAnotherAreFoundInTurn() {
        // Act: A3, then C4
        let roll = NoteRoll.analyze(Self.play([[57], [60]]))

        // Assert
        #expect(roll.notes.map(\.midi) == [57, 60])
        let first = roll.notes[0]
        let second = roll.notes[1]
        #expect(abs(first.start) < 0.15)
        #expect(abs(first.end - 1) < 0.15)
        #expect(abs(second.start - 1) < 0.15)
    }

    @Test func aChordsThreeNotesAreFoundTogether() {
        // Act: A major, A3 C♯4 E4
        let roll = NoteRoll.analyze(Self.play([[57, 61, 64]], seconds: 2))

        // Assert: and no octave or twelfth ghosts
        #expect(Set(roll.notes(at: 1).map(\.midi)) == [57, 61, 64])
    }

    @Test func theLowEStringReadsAsItselfEvenWithAWeakFundamental() {
        // Act: E2 with its fundamental at a fifth of its usual strength
        let roll = NoteRoll.analyze(Self.play([[40]], seconds: 2, fundamental: 0.2))

        // Assert: not E3, an octave up
        #expect(roll.notes(at: 1).map(\.midi) == [40])
    }

    @Test func aBandTunedFlatReadsAsWhatTheyPlayed() {
        // Arrange: E standard, a third of a semitone flat
        let audio = Self.play([[52]], seconds: 2, cents: -35)

        // Act
        let roll = NoteRoll.analyze(audio, tuningOffset: -0.35)

        // Assert
        #expect(roll.notes(at: 1).map(\.midi) == [52])
    }

    @Test func silenceHasNoNotes() {
        // Act
        let roll = NoteRoll.analyze(
            AudioSamples(channels: [[Float](repeating: 0, count: 88_200)], sampleRate: Self.rate))

        // Assert
        #expect(roll.notes.isEmpty)
        #expect(roll.range == nil)
    }

    @Test func aBassesLowEIsInRange() {
        // Act: E1, the low string of a four-string bass
        let roll = NoteRoll.analyze(Self.play([[28]], seconds: 2))

        // Assert
        #expect(roll.notes(at: 1).map(\.midi) == [28])
    }

    @Test func theRangeSpansTheNotesFound() {
        // Act
        let roll = NoteRoll.analyze(Self.play([[45], [64]]))

        // Assert
        #expect(roll.range == 45...64)
    }
}
