import Testing
import Theory

struct KeyTests {
    private static func key(_ name: String) throws -> Key {
        Key(try #require(PitchClass(name: name)))
    }

    @Test func theCircleGoesUpInFifthsFromC() {
        // Act
        let names = Key.circle.map(\.name)

        // Assert
        #expect(names.prefix(4) == ["C major", "G major", "D major", "A major"])
        #expect(names.suffix(2) == ["B♭ major", "F major"])
    }

    @Test(arguments: [
        ("C", 0), ("G", 1), ("D", 2), ("E", 4), ("F♯", 6), ("F", -1), ("B♭", -2), ("D♭", -5),
    ])
    func keySignaturesCountTheirSharpsOrFlats(tonic: String, accidentals: Int) throws {
        // Act & Assert
        #expect(try Self.key(tonic).accidentals == accidentals)
    }

    @Test func gMajorHasItsSevenChordsAndRelativeMinor() throws {
        // Arrange
        let key = try Self.key("G")

        // Act & Assert
        #expect(key.chords.map(key.symbol) == ["G", "Am", "Bm", "C", "D", "Em", "F♯dim"])
        #expect(key.relativeMinor.name() == "E")
        #expect(key.neighbors.subdominant.name == "C major")
        #expect(key.neighbors.dominant.name == "D major")
    }

    @Test func flatKeysSpellTheirChordsWithFlats() throws {
        // Arrange
        let key = try Self.key("F")

        // Act & Assert
        #expect(key.chords.map(key.symbol) == ["F", "Gm", "Am", "B♭", "C", "Dm", "Edim"])
    }

    @Test func notesAreSpelledByLetter() throws {
        // Act & Assert
        #expect(try Self.key("F♯").spelledScale == ["F♯", "G♯", "A♯", "B", "C♯", "D♯", "E♯"])
        #expect(try Self.key("D♭").spelledScale == ["D♭", "E♭", "F", "G♭", "A♭", "B♭", "C"])
        #expect(Spelling.chord(root: "F♯", quality: .minor) == ["F♯", "A", "C♯"])
        #expect(Spelling.chord(root: "E♭", quality: .minor) == ["E♭", "G♭", "B♭"])
        #expect(
            try Self.key("F♯").symbol(Chord(root: PitchClass(5), quality: .diminished)) == "E♯dim")
        #expect(try Self.key("F♯").relativeMinorName == "D♯")
    }
}
