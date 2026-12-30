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

/// Edit › Undo and Redo of a person's change to the chords (Add, Rename
/// or Remove Chord): chords back as they were are dated as they were, so
/// a draft found and stepped back to reads as found, and finding the
/// chords again doesn't ask first.
@MainActor
struct ChordCorrectionUndoTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    /// `symbols`, a change every two seconds from the start.
    private static func changes(_ symbols: String...) throws -> [ChordTimeline.Change] {
        try symbols.enumerated().map {
            ChordTimeline.Change(
                time: Double($0.offset) * 2, chord: try #require(Chord(symbol: $0.element)))
        }
    }

    @Test func undoBringingAFoundDraftBackLeavesItFound() throws {
        // Arrange: a draft found, then a chord renamed
        let journal = try Journal.inMemory(knowing: harborRoad)
        try journal.keepFoundChords(try Self.changes("G", "D"), of: harborRoad, at: Self.noon)
        let found = try #require(try journal.chordTimeline(of: harborRoad))
        let renamed = ChordTimeline(changes: try Self.changes("G", "Em"), source: .corrected)
        let corrected = try journal.correctChords(renamed, of: harborRoad, at: Self.noon + 60)

        // Act: Undo Rename Chord
        try journal.undoCorrection(
            corrected, keeping: found, of: harborRoad, at: Self.noon + 120)

        // Assert: found, so a draft replaces it without asking
        #expect(try journal.chordTimeline(of: harborRoad) == found)
        #expect(throws: Never.self) {
            try journal.keepFoundChords(try Self.changes("A"), of: harborRoad)
        }
        #expect(try journal.invariantViolations() == [])
    }

    @Test func redoOfAnUndoneChangeIsCorrectedAgain() throws {
        // Arrange: a found draft renamed, then the rename undone
        let journal = try Journal.inMemory(knowing: harborRoad)
        try journal.keepFoundChords(try Self.changes("G", "D"), of: harborRoad, at: Self.noon)
        let found = try #require(try journal.chordTimeline(of: harborRoad))
        let renamed = ChordTimeline(changes: try Self.changes("G", "Em"), source: .corrected)
        let corrected = try journal.correctChords(renamed, of: harborRoad, at: Self.noon + 60)
        let undone = try journal.undoCorrection(
            corrected, keeping: found, of: harborRoad, at: Self.noon + 120)

        // Act: Redo Rename Chord
        try journal.undoCorrection(undone, keeping: renamed, of: harborRoad, at: Self.noon + 180)

        // Assert
        #expect(try journal.chordTimeline(of: harborRoad) == renamed)
    }

    /// An Undo that keeps a change made since its change leaves chords no
    /// draft found: corrected.
    @Test func undoKeepingAChangeMadeSinceLeavesTheChordsCorrected() throws {
        // Arrange: a found draft renamed, then a chord added after it
        let journal = try Journal.inMemory(knowing: harborRoad)
        try journal.keepFoundChords(try Self.changes("G", "D"), of: harborRoad, at: Self.noon)
        let renamed = ChordTimeline(changes: try Self.changes("G", "Em"), source: .corrected)
        let corrected = try journal.correctChords(renamed, of: harborRoad, at: Self.noon + 60)
        try journal.correctChords(
            ChordTimeline(changes: try Self.changes("G", "Em", "C"), source: .corrected),
            of: harborRoad, at: Self.noon + 90)
        let undone = ChordTimeline(changes: try Self.changes("G", "D", "C"), source: .corrected)

        // Act: Undo Rename Chord, keeping the chord added
        try journal.undoCorrection(corrected, keeping: undone, of: harborRoad, at: Self.noon + 120)

        // Assert
        #expect(try journal.chordTimeline(of: harborRoad) == undone)
        #expect(throws: Journal.Failure.chordsChanged) {
            try journal.keepFoundChords(try Self.changes("A"), of: harborRoad)
        }
    }
}
