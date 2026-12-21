import PracticeVocabulary
import Testing
import Theory

/// A song's key: the one a person chose, or else the likeliest from its
/// chords and the key heard in its sound.
struct SongKeyTests {
    private static func scale(_ home: String, _ mode: Mode) throws -> ModalScale {
        ModalScale(home: try #require(PitchClass(name: home)), mode: mode)
    }

    private static func chords(_ symbols: String) throws -> [Chord] {
        try symbols.split(separator: " ").map { try #require(Chord(symbol: String($0))) }
    }

    @Test func aChosenKeyStandsOverWhatTheChordsSuggest() throws {
        // Arrange
        let key = SongKey(heard: try Self.scale("C", .ionian), chosen: try Self.scale("D", .dorian))

        // Act
        let likely = key.likely(typed: try Self.chords("G F C G"), found: [])

        // Assert
        #expect(likely?.name == "D Dorian")
    }

    @Test func withNoneChosenTheChordsAndTheHeardKeyAreWeighed() throws {
        // Arrange: heard as C major, but its chords are G Mixolydian
        let key = SongKey(heard: try Self.scale("C", .ionian))

        // Act
        let likely = key.likely(typed: try Self.chords("G F C G"), found: [])

        // Assert
        #expect(likely?.name == "G Mixolydian")
    }

    @Test func theChordsTypedForTheDrillOutweighTheChordsFound() throws {
        // Arrange
        let key = SongKey(heard: nil)
        let found = try Self.chords("G F C G")

        // Act
        let typed = key.likely(typed: try Self.chords("G D Em C"), found: found)
        let untyped = key.likely(typed: [], found: found)

        // Assert
        #expect(typed?.name == "G Ionian")
        #expect(untyped?.name == "G Mixolydian")
    }
}
