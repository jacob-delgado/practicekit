import Foundation
import Library
import PracticeVocabulary
import Testing
import Theory

/// The way chosen to play each of a song's chords, kept beside the song.
struct ChosenChordShapesTests {
    private static func chord(_ symbol: String) throws -> Chord {
        try #require(Chord(symbol: symbol))
    }

    @Test func shapesChosenSurviveSavingBesideTheSong() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        var chords = SongChords(progression: [try Self.chord("Bbmaj7")])
        chords.choose("barre-A", for: try Self.chord("Bbmaj7"))

        // Act
        try ChosenChordShapes(chords.chosen).save(to: folder.url)
        let loaded = try ChosenChordShapes.load(from: folder.url)

        // Assert
        #expect(loaded.chosen == chords.chosen)
        let text = try String(
            contentsOf: folder.url.appending(path: "chords.json"), encoding: .utf8)
        #expect(text.contains("B♭maj7"))
        #expect(!text.contains("progression"))
    }

    @Test func aShapeChosenUnderAnOlderSpellingIsStillChosen() throws {
        // Arrange: saved when G♯ minor was written A♭m
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let json = #"{"chosen":{"A♭m":"barre-E"}}"#
        try Data(json.utf8).write(to: folder.url.appending(path: "chords.json"))

        // Act
        let loaded = try ChosenChordShapes.load(from: folder.url)

        // Assert
        let chord = try Self.chord("G♯m")
        let chords = SongChords(progression: [chord], chosen: loaded.chosen)
        #expect(chords.voicing(for: chord)?.id == "barre-E")
    }

    @Test func aSongWithNoShapesChosenHasNone() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }

        // Act & Assert
        #expect(try ChosenChordShapes.load(from: folder.url).chosen.isEmpty)
    }
}
