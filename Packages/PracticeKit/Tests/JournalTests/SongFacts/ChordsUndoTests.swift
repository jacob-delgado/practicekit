import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing
import Theory

/// The song "Harbor Road" names in these tests.
private let harborRoad = SongID()

/// Edit › Undo and Redo of Find Chords: the chords a draft replaced put
/// back, with when they were found and last corrected, so they read as
/// they did and a new draft asks before replacing them again.
@MainActor
struct ChordsUndoTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    /// `symbols`, a change every two seconds from the start.
    private static func changes(_ symbols: String...) throws -> [ChordTimeline.Change] {
        try symbols.enumerated().map {
            ChordTimeline.Change(
                time: Double($0.offset) * 2, chord: try #require(Chord(symbol: $0.element)))
        }
    }

    /// `symbols` as a person keeps them, by `source`: corrected from a
    /// draft found first, or added by hand to a song never found.
    private static func keptByAPerson(
        _ source: ChordTimeline.Source, in journal: Journal
    ) throws -> ChordTimeline {
        if source == .corrected {
            try journal.keepFoundChords(try changes("G", "D"), of: harborRoad, at: noon)
        }
        let chords = ChordTimeline(changes: try changes("G", "Em"), source: source)
        try journal.correctChords(chords, of: harborRoad, at: noon + 60)
        return try #require(try journal.chordTimeline(of: harborRoad))
    }

    @Test(arguments: [ChordTimeline.Source.corrected, .added])
    func undoPutsAPersonsChordsBackAsTheyCameAndRedoTheDraft(
        source: ChordTimeline.Source
    ) throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad)
        let theirs = try Self.keptByAPerson(source, in: journal)
        let replaced = try journal.replaceChords(
            withFound: try Self.changes("C", "D"), of: harborRoad, at: Self.noon + 120)
        let draft = try #require(try journal.chordTimeline(of: harborRoad))

        // Act: Undo
        let undone = try journal.restoreChords(before: replaced, of: harborRoad)

        // Assert: theirs, as they came, so a draft asks first again
        #expect(try journal.chordTimeline(of: harborRoad) == theirs)
        #expect(throws: Journal.Failure.chordsChanged) {
            try journal.keepFoundChords(try Self.changes("A"), of: harborRoad)
        }
        #expect(try journal.invariantViolations() == [])

        // Act: Redo
        try journal.restoreChords(before: undone, of: harborRoad)

        // Assert: the draft, found
        #expect(try journal.chordTimeline(of: harborRoad) == draft)
    }

    @Test func undoOfAFirstFindLeavesNoChordsNeverFound() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad)
        let replaced = try journal.keepFoundChords(try Self.changes("G", "D"), of: harborRoad)

        // Act
        try journal.restoreChords(before: replaced, of: harborRoad)

        // Assert
        #expect(try journal.chordTimeline(of: harborRoad) == nil)
        #expect(try journal.invariantViolations() == [])
    }

    /// Undo after a second find puts the first draft back, as found.
    @Test func undoOfAFindAgainPutsTheDraftBeforeBack() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad)
        try journal.keepFoundChords(try Self.changes("G", "D"), of: harborRoad, at: Self.noon)
        let first = try journal.chordTimeline(of: harborRoad)
        let replaced = try journal.keepFoundChords(
            try Self.changes("C"), of: harborRoad, at: Self.noon + 60)

        // Act
        try journal.restoreChords(before: replaced, of: harborRoad)

        // Assert
        #expect(try journal.chordTimeline(of: harborRoad) == first)
    }

    /// The draft corrected and stepped back to as it was, as Remove Chord
    /// and its Undo leave it, holds the chords the find put there: Undo
    /// Find Chords puts back what it replaced, whenever the draft was
    /// last corrected.
    @Test func undoOfAFindPutsBackOverTheDraftCorrectedBackAsItWas() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad)
        let theirs = try Self.keptByAPerson(.added, in: journal)
        let replaced = try journal.replaceChords(
            withFound: try Self.changes("C", "D"), of: harborRoad, at: Self.noon + 120)
        let draft = try #require(try journal.chordTimeline(of: harborRoad))
        try journal.correctChords(draft, of: harborRoad, at: Self.noon + 180)

        // Act
        try journal.restoreChords(before: replaced, of: harborRoad)

        // Assert
        #expect(try journal.chordTimeline(of: harborRoad) == theirs)
    }

    /// Chords changed in another window since the find stay: its Undo is
    /// refused, and changes nothing.
    @Test func undoOfAFindRefusesChordsChangedSince() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad)
        let replaced = try journal.keepFoundChords(try Self.changes("G", "D"), of: harborRoad)
        let elsewhere = ChordTimeline(changes: try Self.changes("G", "Em"), source: .corrected)
        try journal.correctChords(elsewhere, of: harborRoad)

        // Act & Assert
        #expect(throws: Journal.Failure.chordsChanged) {
            try journal.restoreChords(before: replaced, of: harborRoad)
        }
        #expect(try journal.chordTimeline(of: harborRoad) == elsewhere)
    }
}
