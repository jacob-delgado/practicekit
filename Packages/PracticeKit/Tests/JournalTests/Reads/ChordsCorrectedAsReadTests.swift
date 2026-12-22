import Journal
import PracticeVocabulary
import Testing
import Theory

/// The song "Harbor Road" names in these tests.
private let harborRoad = SongID()

/// A song's chords corrected as a window read them: refused until read,
/// and each correction measured on the chords read, so its Undo takes out
/// only what it brought.
@MainActor
struct ChordsCorrectedAsReadTests {
    private static func chord(_ symbol: String) throws -> Chord {
        try #require(Chord(symbol: symbol))
    }

    @Test func aCorrectionToChordsNotReadIsRefusedAndChangesNothing() throws {
        // Arrange: a read that failed leaves them unread
        var chords = JournalRead<ChordTimeline?>.unread
        let minor = try Self.chord("Am")

        // Act & Assert
        #expect(throws: JournalRead<ChordTimeline?>.NotRead.self) {
            try chords.correct { $0.add(minor, at: 6) }
        }
        #expect(chords == .unread)
    }

    @Test func aChordAddedWhereNoneWereIsAPersonsFromTheStart() throws {
        // Arrange: read, and none yet
        var chords = JournalRead<ChordTimeline?>.read(nil)
        let added = ChordTimeline.Change(time: 6, chord: try Self.chord("Am"))

        // Act
        let (corrected, edit) = try chords.correct { $0.add(added.chord, at: added.time) }

        // Assert
        #expect(corrected == ChordTimeline(changes: [added], source: .added))
        #expect(edit.brought == [added])
        #expect(chords == .read(corrected))
    }

    /// Add Chord tried while a read had failed, then again once one
    /// worked, and undone: the Undo takes out only the chord added. An
    /// Edit measured from the chords seen before the read, none, brought
    /// every chord read, and its Undo kept none, for everyone.
    @Test func undoOfAChordAddedAfterAFailedReadTakesOutOnlyThatChord() throws {
        // Arrange: G D Em kept by a person; a read here that failed
        let journal = try Journal.inMemory(knowing: harborRoad)
        let kept = ChordTimeline(
            changes: [
                .init(time: 0, chord: try Self.chord("G")),
                .init(time: 4, chord: try Self.chord("D")),
                .init(time: 8, chord: try Self.chord("Em")),
            ], source: .corrected)
        try journal.correctChords(kept, of: harborRoad)
        var chords = JournalRead<ChordTimeline?>.unread
        let minor = try Self.chord("Am")
        #expect(throws: JournalRead<ChordTimeline?>.NotRead.self) {
            try chords.correct { $0.add(minor, at: 6) }
        }

        // Act: read, add Am, then undo it, each kept as the player keeps them
        chords = .read(try journal.chordTimeline(of: harborRoad))
        let (added, adding) = try chords.correct { $0.add(minor, at: 6) }
        try journal.correctChords(added, of: harborRoad)
        let (undone, _) = try chords.correct { $0.undo(adding) }
        try journal.correctChords(undone, of: harborRoad)

        // Assert: G D Em, never none
        #expect(adding.brought == [.init(time: 6, chord: minor)])
        #expect(try journal.chordTimeline(of: harborRoad)?.changes == kept.changes)
    }
}
