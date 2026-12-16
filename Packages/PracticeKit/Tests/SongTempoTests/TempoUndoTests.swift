import Foundation
import Journal
import Library
import SongTempo
import Testing

/// Undoing a song's tempo change puts its tempo and its runs back, or
/// neither; when only the tempo could be put back, Try Again, or the
/// song's next change, puts the runs back first.
@MainActor
struct TempoUndoTests {
    @Test func anUndoWhoseRunsNorTempoCanBeWrittenIsPartlyDone() throws {
        // Arrange: halved; then undone while the runs can't move back and
        // the song's folder gets locked
        let song = try PlayedSong()
        defer { song.remove() }
        var announced = 0
        let corrector = TempoCorrector(journal: song.journal) { announced += 1 }
        let saved = try corrector.save(try corrector.saving(.halve, for: song.song))
        song.fillDisk(lockingTheSong: true)

        // Act
        #expect(throws: LibraryProblems.PartlySaved.self) { try corrector.undo(saved) }

        // Assert: the tempo put back and every window told; the runs
        // still halved
        #expect(song.savedTempo == 184)
        #expect(song.tempos == [35, 42])
        #expect(announced == 2)
    }

    @Test func tryingAPartlyDoneUndoAgainPutsTheRunsBack() throws {
        // Arrange: halved, the undo partly done, then a run played at 184
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        let saved = try corrector.save(try corrector.saving(.halve, for: song.song))
        try Self.undoPartly(saved, of: song, with: corrector)
        try song.play([184], at: .now + 60)

        // Act
        try corrector.undo(saved)

        // Assert: those halved put back exactly; the one played since kept
        #expect(song.savedTempo == 184)
        #expect(song.tempos == [70, 84, 184])
    }

    @Test func aChangeAfterAPartlyDoneUndoMovesTheRunsFromTheTempoPutBack() throws {
        // Arrange: halved, the undo partly done, then 120 typed
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        let saved = try corrector.save(try corrector.saving(.halve, for: song.song))
        try Self.undoPartly(saved, of: song, with: corrector)
        let typing = try corrector.saving(.typed(bpm: 120), for: song.song)

        // Act
        try corrector.save(typing)

        // Assert: back to 70 and 84 of 184 first, then to 120
        #expect(song.savedTempo == 120)
        #expect(song.tempos == [46, 55])
    }

    @Test func aRunKeptOutsideTheJournalFollowsAPartlyDoneUndoOnceFinished() throws {
        // Arrange: halved, the undo partly done, then tried again
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        let playedAt = Date.now - 60
        let saved = try corrector.save(try corrector.saving(.halve, for: song.song))
        try Self.undoPartly(saved, of: song, with: corrector)
        try corrector.undo(saved)

        // Act
        let kept = corrector.tempo(91, ofSong: song.song.relativePath, playedAt: playedAt)

        // Assert: put back exactly, as the journal's runs were
        #expect(kept == 91)
    }

    @Test func undoingTwoChangesInTurnPutsBackTheFirstTempo() throws {
        // Arrange: halved, then 120 typed, then that undone
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        let halved = try corrector.save(try corrector.saving(.halve, for: song.song))
        let typed = try corrector.save(try corrector.saving(.typed(bpm: 120), for: song.song))
        try corrector.undo(typed)

        // Act
        try corrector.undo(halved)

        // Assert: estimated again, as found
        #expect(song.info == SongInfo(tempoBPM: 184, title: "Harbor Road"))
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

    /// Undoes `saved` while the disk is full and the song gets locked, so
    /// only its tempo is put back; then frees the disk.
    private static func undoPartly(
        _ saved: TempoCorrector.Saved, of song: PlayedSong, with corrector: TempoCorrector
    ) throws {
        song.fillDisk(lockingTheSong: true)
        defer { try? song.disk.free() }
        do {
            try corrector.undo(saved)
        } catch is LibraryProblems.PartlySaved {
            return
        }
        throw PlayedSong.NotPartlySaved()
    }
}
