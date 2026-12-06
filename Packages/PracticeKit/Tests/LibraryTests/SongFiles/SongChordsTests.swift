import Foundation
import Library
import Testing
import Theory

struct SongChordsTests {
    private static func chord(_ symbol: String) throws -> Chord {
        try #require(Chord(symbol: symbol))
    }

    @Test func aProgressionKeepsItsOrderAndListsEachChordOnce() throws {
        // Arrange
        var chords = SongChords()

        // Act
        for symbol in ["G", "D", "Em", "C", "G", "D"] { chords.append(try Self.chord(symbol)) }

        // Assert
        #expect(chords.progression.map(\.symbol) == ["G", "D", "Em", "C", "G", "D"])
        #expect(chords.chords.map(\.symbol) == ["G", "D", "Em", "C"])
    }

    @Test func theEasiestWayIsUsedUntilAnotherIsChosen() throws {
        // Arrange
        var chords = SongChords()
        let chordF = try Self.chord("F")
        chords.append(chordF)
        let easiest = chords.voicing(for: chordF)

        // Act
        chords.choose("barre-E", for: chordF)

        // Assert
        #expect(easiest?.difficulty == 2)
        #expect(chords.voicing(for: chordF)?.chart == "133211")
    }

    @Test func removingTheLastOfAChordForgetsItsShape() throws {
        // Arrange
        var chords = SongChords()
        let chordF = try Self.chord("F")
        chords.append(chordF)
        chords.append(try Self.chord("C"))
        chords.choose("barre-E", for: chordF)

        // Act
        chords.remove(at: 0)
        chords.append(chordF)

        // Assert: the easiest way again
        #expect(chords.voicing(for: chordF)?.id != "barre-E")
    }

    @Test func chordsSurviveSavingBesideTheSong() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        var chords = SongChords()
        chords.append(try Self.chord("Bbmaj7"))
        chords.choose("barre-A", for: try Self.chord("Bbmaj7"))

        // Act
        try chords.save(to: folder.url)
        let loaded = try SongChords.load(from: folder.url)

        // Assert
        #expect(loaded == chords)
        let text = try String(
            contentsOf: folder.url.appending(path: "chords.json"), encoding: .utf8)
        #expect(text.contains("B♭maj7"))
    }

    @Test func aShapeChosenUnderAnOlderSpellingIsStillChosen() throws {
        // Arrange: saved when G♯ minor was written A♭m
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let json = #"{"chosen":{"A♭m":"barre-E"},"progression":["E","A♭m"]}"#
        try Data(json.utf8).write(to: folder.url.appending(path: "chords.json"))

        // Act
        let loaded = try SongChords.load(from: folder.url)

        // Assert
        let chord = try Self.chord("G♯m")
        #expect(loaded.progression.last == chord)
        #expect(loaded.voicing(for: chord)?.id == "barre-E")
    }

    @Test func aSongWithoutChordsHasNone() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }

        // Act & Assert
        #expect(try SongChords.load(from: folder.url).progression.isEmpty)
    }

    @Test func replacingTheProgressionKeepsShapesOfChordsStillInIt() throws {
        // Arrange
        var chords = SongChords()
        let chordF = try Self.chord("F")
        let chordC = try Self.chord("C")
        chords.setProgression([chordF, chordC])
        chords.choose("barre-E", for: chordF)
        chords.choose("capo-3-A", for: chordC)

        // Act
        chords.setProgression([chordF, try Self.chord("G")])

        // Assert
        #expect(chords.chosen == ["F": "barre-E"])
        #expect(chords.progression.map(\.symbol) == ["F", "G"])
    }
}
