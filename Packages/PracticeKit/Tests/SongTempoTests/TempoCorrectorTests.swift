import Foundation
import Journal
import Library
import SongTempo
import Testing

/// A song's tempo corrected: saved beside the song, with the runs at the
/// old tempo moved to match, or neither; and when only the tempo could be
/// saved, Try Again moves the runs.
@MainActor
struct TempoCorrectorTests {
    @Test func halvingTheTempoSavesItAndHalvesTheRuns() throws {
        // Arrange
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        let halving = try corrector.saving(.halve, for: song.song)

        // Act
        try corrector.save(halving)

        // Assert
        #expect(song.savedTempo == 92)
        #expect(song.tempos == [35, 42])
    }

    @Test func aTempoConfirmedAsFoundMovesNoRun() throws {
        // Arrange
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        let confirming = try corrector.saving(nil, for: song.song)

        // Act
        try corrector.save(confirming)

        // Assert
        #expect(song.info.isTempoConfirmed)
        #expect(song.savedTempo == 184)
        #expect(song.tempos == [70, 84])
    }

    @Test func aTempoWhoseRunsCantMoveIsPutBack() throws {
        // Arrange
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        let halving = try corrector.saving(.halve, for: song.song)
        song.fillDisk()

        // Act
        #expect(throws: Journal.Failure.notSaved) { try corrector.save(halving) }

        // Assert
        #expect(song.savedTempo == 184)
        #expect(song.tempos == [70, 84])
    }

    @Test func aTempoThatCantBePutBackIsSaidToBePartlySaved() throws {
        // Arrange: the runs can't move, and by then the song's folder
        // can't be written either
        let song = try PlayedSong()
        defer { song.remove() }
        var announced = 0
        let corrector = TempoCorrector(journal: song.journal) { announced += 1 }
        let halving = try corrector.saving(.halve, for: song.song)
        song.fillDisk(lockingTheSong: true)

        // Act
        #expect(throws: LibraryProblems.PartlySaved.self) { try corrector.save(halving) }

        // Assert: every window reads the tempo saved, which the runs don't
        // match yet
        #expect(song.savedTempo == 92)
        #expect(song.tempos == [70, 84])
        #expect(announced == 1)
    }

    @Test func tryingAPartlySavedTempoAgainMovesTheRunsPlayedBeforeIt() throws {
        // Arrange: halved, but only the tempo saved; then a run played at
        // the new tempo
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        let halving = try corrector.saving(.halve, for: song.song)
        song.fillDisk(lockingTheSong: true)
        #expect(throws: LibraryProblems.PartlySaved.self) { try corrector.save(halving) }
        try song.disk.free()
        try song.play([46], at: .now + 60)

        // Act
        try corrector.save(halving)

        // Assert
        #expect(song.savedTempo == 92)
        #expect(song.tempos == [35, 42, 46])
    }

    @Test func undoPutsTheTempoAndTheRunsBack() throws {
        // Arrange
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        let saved = try corrector.save(try corrector.saving(.halve, for: song.song))

        // Act
        try corrector.undo(saved)

        // Assert: estimated again, as found
        #expect(song.info == SongInfo(tempoBPM: 184, title: "Harbor Road"))
        #expect(song.tempos == [70, 84])
    }

    @Test func aTempoCanOnlyBeCorrectedWithTheJournalOpen() throws {
        // Arrange
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: nil)
        let halving = try corrector.saving(.halve, for: song.song)

        // Act
        #expect(throws: TempoCorrector.Failure.journalNotOpened) { try corrector.save(halving) }

        // Assert
        #expect(!corrector.canCorrect)
        #expect(song.savedTempo == 184)
    }

    @Test func whatACorrectionMovesIsSaidBeforeItIsChosen() throws {
        // Arrange
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)

        // Act
        let moves = try corrector.moves(ofSong: song.song)

        // Assert
        #expect(moves == TempoCorrector.Moves(bestClean: 84, moved: 2))
    }
}
