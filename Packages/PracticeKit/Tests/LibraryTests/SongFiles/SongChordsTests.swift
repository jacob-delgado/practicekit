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

    @Test(arguments: ["Bm", "Dm", "Em"])
    func aFourStringShapeChosenStaysChosenWhereverItsRootIs(symbol: String) throws {
        // Arrange
        var chords = SongChords()
        let chord = try Self.chord(symbol)
        chords.append(chord)

        // Act
        chords.choose("small", for: chord)

        // Assert
        #expect(chords.voicing(for: chord)?.id == "small")
    }

    /// G to C, which can share a capo on fret 3 or 5 (G also has one on 7).
    private static func gToC() throws -> SongChords {
        var chords = SongChords()
        chords.setProgression([try chord("G"), try chord("C")])
        return chords
    }

    @Test func withNoCapoNoChordOffersACapoShape() throws {
        // Arrange
        let chords = try Self.gToC()
        let chordG = try Self.chord("G")

        // Act
        let ways = chords.ways(toPlay: chordG)

        // Assert
        #expect(chords.capo() == 0)
        #expect(!ways.isEmpty && ways.allSatisfy { $0.capo == 0 })
    }

    @Test func everyChordIsPlayedBehindTheOneCapo() throws {
        // Arrange
        var chords = try Self.gToC()
        let (chordG, chordC) = (try Self.chord("G"), try Self.chord("C"))

        // Act
        chords.useCapo(3)

        // Assert: only capos both chords can use are offered
        #expect(chords.capos == [0, 3, 5])
        #expect(chords.capo() == 3)
        for chord in [chordG, chordC] {
            #expect(chords.voicing(for: chord)?.capo == 3)
            #expect(chords.ways(toPlay: chord).allSatisfy { $0.capo == 3 })
        }
    }

    @Test func behindACapoEachChordIsAnOpenShapeSoundingAsIt() throws {
        // Arrange
        var chords = try Self.gToC()

        // Act
        chords.useCapo(3)

        // Assert: G is played as the E shape, C as the A shape
        let shapes = chords.shapesBehindTheCapo()
        #expect(shapes.map(\.shape.symbol) == ["E", "A"])
        #expect(shapes.map(\.sounds.symbol) == ["G", "C"])
    }

    @Test func withNoCapoNoChordIsPlayedAsAnotherShape() throws {
        // Act
        let chords = try Self.gToC()

        // Assert
        #expect(chords.shapesBehindTheCapo().isEmpty)
    }

    @Test func aChordPutInFrontKeepsTheCapo() throws {
        // Arrange: G and C behind a capo on 3
        var chords = try Self.gToC()
        chords.useCapo(3)
        let chordF = try Self.chord("F")

        // Act: F, not chosen yet, put first
        chords.setProgression([chordF, try Self.chord("G"), try Self.chord("C")])

        // Assert: still behind the capo, F in its easiest shape there
        #expect(chords.capo() == 3)
        #expect(chords.voicing(for: chordF)?.capo == 3)
    }

    @Test func choosingAShapeBehindACapoMovesTheOtherChordsThere() throws {
        // Arrange
        var chords = try Self.gToC()
        let (chordG, chordC) = (try Self.chord("G"), try Self.chord("C"))

        // Act: G as the D shape behind a capo on 5
        chords.choose("capo-5-D", for: chordG)

        // Assert
        #expect(chords.capo() == 5)
        #expect(chords.voicing(for: chordG)?.id == "capo-5-D")
        #expect(chords.voicing(for: chordC)?.capo == 5)
    }

    @Test func aShapeBehindACapoNotEveryChordHasIsNotChosen() throws {
        // Arrange
        var chords = try Self.gToC()
        let (chordG, chordC) = (try Self.chord("G"), try Self.chord("C"))

        // Act: G as the C shape behind a capo on 7, which C can't use
        chords.choose("capo-7-C", for: chordG)

        // Assert
        #expect(chords.capo() == 0)
        #expect(chords.voicing(for: chordG)?.capo == 0)
        #expect(chords.voicing(for: chordC)?.capo == 0)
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

    @Test func movingTheKeyMovesTheChordsWithTheirShapes() throws {
        // Arrange: F as an E-shape barre, then C
        var chords = SongChords()
        chords.setProgression([try Self.chord("F"), try Self.chord("C")])
        chords.choose("barre-E", for: try Self.chord("F"))

        // Act: up 2 frets
        let moved = chords.transposed(by: KeyShift(semitones: 2))

        // Assert: G and D, G still an E-shape barre
        #expect(moved.progression.map(\.symbol) == ["G", "D"])
        #expect(moved.voicing(for: try Self.chord("G"))?.id == "barre-E")
    }

    /// A capo moves with the Key: G and C behind a capo at fret 3, a half
    /// step up, are A♭ and D♭ with the same shapes behind one at fret 4.
    @Test func movingTheKeyMovesTheCapoWithIt() throws {
        // Arrange
        var chords = SongChords()
        chords.setProgression([try Self.chord("G"), try Self.chord("C")])
        chords.choose("capo-3-E", for: try Self.chord("G"))

        // Act
        let moved = chords.transposed(by: KeyShift(semitones: 1))

        // Assert
        #expect(moved.capo() == 4)
        #expect(moved.voicing(for: try Self.chord("A♭"))?.id == "capo-4-E")
        #expect(moved.voicing(for: try Self.chord("D♭"))?.id == "capo-4-A")
    }

    /// A capo can't go past fret 7: moved that far, the chords go back
    /// to their easiest ways.
    @Test func aCapoMovedPastItsLastFretComesOff() throws {
        // Arrange: G at capo 7, its C shape
        var chords = SongChords()
        chords.setProgression([try Self.chord("G")])
        chords.choose("capo-7-C", for: try Self.chord("G"))

        // Act
        let moved = chords.transposed(by: KeyShift(semitones: 1))

        // Assert
        #expect(moved.capo() == 0)
    }

    /// Saving writes the chords moved back by the Key shift, so a capo
    /// that comes off moved must come back moved back.
    @Test(arguments: [12, -12, -3, 5])
    func movingTheKeyAndBackKeepsTheCapo(semitones: Int) throws {
        // Arrange: G and C behind a capo on 3
        var chords = try Self.gToC()
        chords.useCapo(3)

        // Act
        let back = chords.transposed(by: KeyShift(semitones: semitones))
            .transposed(by: KeyShift(semitones: -semitones))

        // Assert
        #expect(back == chords)
    }

    /// The capo goes round the octave: moved an octave it stays on its
    /// fret, and moved down past fret 1 it comes back near the top.
    @Test(arguments: [
        (chord: "G", way: "capo-3-E", shift: 12, moved: "G", movedWay: "capo-3-E"),
        (chord: "A♭", way: "capo-1-G", shift: -7, moved: "D♭", movedWay: "capo-6-G"),
    ])
    func aCapoMovedRoundTheOctaveStaysOnTheNeck(
        chord: String, way: String, shift: Int, moved: String, movedWay: String
    ) throws {
        // Arrange
        var chords = SongChords()
        chords.setProgression([try Self.chord(chord)])
        chords.choose(way, for: try Self.chord(chord))

        // Act
        let shifted = chords.transposed(by: KeyShift(semitones: shift))

        // Assert
        #expect(shifted.voicing(for: try Self.chord(moved))?.id == movedWay)
    }

    @Test func movingTheKeyBackGivesTheChordsAsTheyWere() throws {
        // Arrange
        var chords = SongChords()
        chords.setProgression([try Self.chord("F"), try Self.chord("C")])
        chords.choose("barre-E", for: try Self.chord("F"))

        // Act
        let back = chords.transposed(by: KeyShift(semitones: 2))
            .transposed(by: KeyShift(semitones: -2))

        // Assert
        #expect(back == chords)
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
        chords.choose("barre-A", for: chordC)

        // Act
        chords.setProgression([chordF, try Self.chord("G")])

        // Assert
        #expect(chords.chosen == ["F": "barre-E"])
        #expect(chords.progression.map(\.symbol) == ["F", "G"])
    }

    @Test func theCapoOnYourGuitarFillsInTheSongsUntilAWayIsChosen() throws {
        // Arrange: G and C, which have shapes behind a capo at fret 3
        var chords = SongChords()
        chords.setProgression([try Self.chord("G"), try Self.chord("C")])

        // Act
        let capo = chords.capo(yourCapo: 3)

        // Assert
        #expect(capo == 3)
        #expect(chords.voicing(for: try Self.chord("G"), yourCapo: 3)?.capo == 3)
    }

    @Test func aWayChosenStandsOverTheCapoOnYourGuitar() throws {
        // Arrange: G chosen in its open shape
        var chords = SongChords()
        let chordG = try Self.chord("G")
        chords.setProgression([chordG, try Self.chord("C")])
        let open = try #require(chords.voicing(for: chordG))
        chords.choose(open.id, for: chordG)

        // Act
        let capo = chords.capo(yourCapo: 3)

        // Assert
        #expect(capo == 0)
        #expect(chords.voicing(for: chordG, yourCapo: 3) == open)
    }

    @Test func aCapoWhereAChordHasNoShapeIsSaid() throws {
        // Arrange: G and C♯m; G is the E shape behind a capo at fret 3,
        // but C♯m has no open shape there
        var chords = SongChords()
        let sharpMinor = try Self.chord("C#m")
        chords.setProgression([try Self.chord("G"), sharpMinor])

        // Act
        let mismatch = chords.mismatch(yourCapo: 3)

        // Assert
        #expect(mismatch == .noShape(sharpMinor))
        #expect(chords.capo(yourCapo: 3) == 0)
    }

    @Test func shapesChosenForAnotherCapoAreSaid() throws {
        // Arrange: G's open shape chosen, so the song is played with no capo
        var chords = SongChords()
        let chordG = try Self.chord("G")
        chords.setProgression([chordG, try Self.chord("C")])
        chords.choose(try #require(chords.voicing(for: chordG)).id, for: chordG)

        // Act
        let mismatch = chords.mismatch(yourCapo: 3)

        // Assert
        #expect(mismatch == .shapesChosen(capo: 0))
    }

    @Test func aCapoTheChordsAreShownBehindIsNoMismatch() throws {
        // Arrange
        var chords = SongChords()
        chords.setProgression([try Self.chord("G"), try Self.chord("C")])

        // Act & Assert
        #expect(chords.mismatch(yourCapo: 3) == nil)
        #expect(chords.mismatch(yourCapo: 0) == nil)
    }

    /// With no chords typed there are no shapes to disagree with: a capo
    /// on the guitar mustn't be told to move to a fret nothing offers.
    @Test func aSongWithNoChordsYetHasNoCapoMismatch() {
        // Arrange
        let chords = SongChords()

        // Act
        let mismatch = chords.mismatch(yourCapo: 3)

        // Assert
        #expect(mismatch == nil)
    }
}
