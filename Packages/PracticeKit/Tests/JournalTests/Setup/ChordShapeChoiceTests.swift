import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing
import Theory

/// The song "Song A" names in these tests.
private let songA = SongID()

/// The way each person chose to play each of a song's chords, kept in
/// their setup of it: theirs alone, and kept whole, so a chord gone from
/// the song loses its shape at their next choice.
@MainActor
struct ChordShapeChoiceTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)

    /// A journal knowing Song A, its progression G, Em, C and G♯m.
    private static func journal(on store: RefusingStore? = nil) throws -> Journal {
        let journal = try store?.journal() ?? Journal.inMemory()
        try journal.know(songA)
        let chords = try ["G", "Em", "C", "G♯m"].map { try #require(Chord(symbol: $0)) }
        try journal.setProgression(chords, of: songA)
        return journal
    }

    @Test func aSongNoShapeWasChosenForHasNone() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let shapes = try journal.chordShapes(of: songA, for: sam)

        // Assert: none, and reading kept nothing
        #expect(shapes == [:])
        #expect(try journal.rowCounts()["SongSetup"] == 0)
    }

    @Test func shapesReadBackAsChosen() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        try journal.setChordShapes(["G": "G-open", "Em": "Em-barre-7"], of: songA, for: sam)

        // Assert
        let shapes = try journal.chordShapes(of: songA, for: sam)
        #expect(shapes == ["G": "G-open", "Em": "Em-barre-7"])
    }

    /// A chord gone from the song shows no shape, though its row stays
    /// until the person next chooses.
    @Test func aChordGoneFromTheSongHasNoShape() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setChordShapes(["G": "G-open", "Em": "Em-open"], of: songA, for: sam)

        // Act
        try journal.setProgression([try #require(Chord(symbol: "G"))], of: songA)

        // Assert
        #expect(try journal.chordShapes(of: songA, for: sam) == ["G": "G-open"])
    }

    @Test func eachPersonChoosesTheirOwnShapes() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)

        // Act
        try journal.setChordShapes(["G": "G-open"], of: songA, for: sam)
        try journal.setChordShapes(["G": "G-barre-3"], of: songA, for: alex)

        // Assert
        #expect(try journal.chordShapes(of: songA, for: sam) == ["G": "G-open"])
        #expect(try journal.chordShapes(of: songA, for: alex) == ["G": "G-barre-3"])
    }

    /// The whole set is kept, as chords.json was written whole: a chord
    /// left out loses its shape.
    @Test func shapesChosenAgainReplaceTheSet() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setChordShapes(["G": "G-open", "Em": "Em-open"], of: songA, for: sam)

        // Act
        try journal.setChordShapes(["G": "G-barre-3", "C": "C-open"], of: songA, for: sam)

        // Assert
        #expect(try journal.chordShapes(of: songA, for: sam) == ["G": "G-barre-3", "C": "C-open"])
        #expect(try journal.rowCounts()["ChordShapeChoice"] == 2)
        #expect(try journal.invariantViolations() == [])
    }

    /// A chord is kept as `Chord(symbol:)` spells it now, as the song's
    /// own chords are; a symbol that names no chord is left out.
    @Test func aShapeIsKeptForTheChordAsItIsSpelledNow() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        try journal.setChordShapes(["A♭m": "Abm-barre-4", "nonsense": "x"], of: songA, for: sam)

        // Assert
        #expect(try journal.chordShapes(of: songA, for: sam) == ["G♯m": "Abm-barre-4"])
        #expect(try journal.invariantViolations() == [])
    }

    /// Each part of the setup is written alone: the player's settings
    /// kept after a shape is chosen leave the shape.
    @Test func thePlayersSettingsLeaveTheShapes() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setChordShapes(["G": "G-open"], of: songA, for: sam)
        var slower = SongSettings()
        slower.speed = 0.5

        // Act
        try journal.setSongSettings(slower, of: songA, for: sam, at: Self.monday)

        // Assert
        #expect(try journal.chordShapes(of: songA, for: sam) == ["G": "G-open"])
        #expect(try journal.songSettings(of: songA, for: sam) == slower)
        #expect(try journal.rowCounts()["SongSetup"] == 1)
    }

    /// A refused write's shapes are no shapes: on macOS 27.0.x its
    /// rollback left them in the setup's list in hand, for the next
    /// write to keep.
    @Test func shapesWhoseWriteWasRefusedAreNoShapes() throws {
        // Arrange
        let store = RefusingStore()
        let journal = try Self.journal(on: store)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setChordShapes(["G": "G-open"], of: songA, for: sam)
        store.refusing {
            try journal.setChordShapes(["G": "G-open", "C": "C-open"], of: songA, for: sam)
        }

        // Act
        try journal.setChordShapes(["G": "G-barre-3"], of: songA, for: sam)

        // Assert
        #expect(try journal.chordShapes(of: songA, for: sam) == ["G": "G-barre-3"])
        #expect(try journal.rowCounts()["ChordShapeChoice"] == 1)
    }

    @Test func shapesForSomeoneBeingRemovedAreRefused() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addPerson(named: "Alex", role: .student)
        try journal.beginRemoving(sam)

        // Act & Assert
        #expect(throws: Journal.Failure.personBeingRemoved) {
            try journal.setChordShapes(["G": "G-open"], of: songA, for: sam)
        }
        #expect(try journal.rowCounts()["ChordShapeChoice"] == 0)
    }

    /// Shapes chosen before their removal began are theirs as they were:
    /// the refusal holds for a setup there already.
    @Test func shapesKeptForSomeoneBeingRemovedAreNotChanged() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addPerson(named: "Alex", role: .student)
        try journal.setChordShapes(["G": "G-barre-3"], of: songA, for: sam)
        try journal.beginRemoving(sam)

        // Act & Assert
        #expect(throws: Journal.Failure.personBeingRemoved) {
            try journal.setChordShapes(["G": "G-open"], of: songA, for: sam)
        }
        #expect(try journal.chordShapes(of: songA, for: sam) == ["G": "G-barre-3"])
    }
}
