import Foundation
import Journal
import Library
import PracticeVocabulary
import SongTempo
import Testing

/// Undoing a song's tempo change puts its tempo back, and Redo saves it
/// again, each in turn: never past a change made since.
@MainActor
struct TempoUndoTests {
    @Test func undoingTwoChangesInTurnPutsBackTheFirstTempo() throws {
        // Arrange: halved, then 120 typed, then that undone
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        let halved = try corrector.save(try corrector.saving(.halve, for: song.song))
        let typed = try corrector.save(try corrector.saving(.typed(bpm: 120), for: song.song))
        _ = try corrector.undo(typed)

        // Act
        _ = try corrector.undo(halved)

        // Assert: estimated again, as found
        #expect(song.saved == SongTempo(foundBPM: 184))
        #expect(song.tempos == [70, 84])
    }

    @Test func redoingTwoUndoneChangesInTurnSavesTheLast() throws {
        // Arrange: halved, then 120 typed; both undone, then the halving
        // redone
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        let halved = try corrector.save(try corrector.saving(.halve, for: song.song))
        let typed = try corrector.save(try corrector.saving(.typed(bpm: 120), for: song.song))
        let typingUndone = try corrector.undo(typed)
        try corrector.redo(try corrector.undo(halved))

        // Act
        try corrector.redo(typingUndone)

        // Assert
        #expect(song.savedTempo == 120)
        #expect(song.tempos == [46, 55])
    }

    @Test func anUndoAfterTheSongChangedAgainIsRefused() throws {
        // Arrange: halved, then 120 typed (in another window, say)
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        let halved = try corrector.save(try corrector.saving(.halve, for: song.song))
        try corrector.save(try corrector.saving(.typed(bpm: 120), for: song.song))

        // Act
        #expect(throws: TempoCorrector.Failure.changedSince) { try corrector.undo(halved) }

        // Assert
        #expect(song.savedTempo == 120)
    }

    @Test func aRedoAfterTheSongChangedAgainIsRefused() throws {
        // Arrange: halved and undone, then 120 typed
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        let undone = try corrector.undo(
            try corrector.save(try corrector.saving(.halve, for: song.song)))
        try corrector.save(try corrector.saving(.typed(bpm: 120), for: song.song))

        // Act
        #expect(throws: TempoCorrector.Failure.changedSince) { try corrector.redo(undone) }

        // Assert
        #expect(song.savedTempo == 120)
    }
}
