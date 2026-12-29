import Foundation
import Journal
import Library
import PracticeVocabulary
import SongTempo
import Testing

/// A song's tempo corrected: one write of its confirmed tempo, which every
/// run on it reads its BPM from, kept as a share of full speed.
@MainActor
struct TempoCorrectorTests {
    @Test func halvingTheTempoSavesItAndTheRunsReadHalved() throws {
        // Arrange
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        let halving = try corrector.saving(.halve, for: song.song)
        let kept = song.keptTempos

        // Act
        try corrector.save(halving)

        // Assert: the song changed, and no run: each reads anew
        #expect(song.saved == SongTempo(foundBPM: 184, confirmedBPM: 92))
        #expect(song.keptTempos == kept)
        #expect(song.tempos == [35, 42])
    }

    @Test func aTempoConfirmedAsFoundChangesNoRun() throws {
        // Arrange
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        let confirming = try corrector.saving(nil, for: song.song)

        // Act
        try corrector.save(confirming)

        // Assert
        #expect(song.saved?.isConfirmed == true)
        #expect(song.savedTempo == 184)
        #expect(song.tempos == [70, 84])
    }

    @Test func aCorrectionTheJournalCantSaveLeavesTheTempoAsItWas() throws {
        // Arrange
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        let halving = try corrector.saving(.halve, for: song.song)
        song.fillDisk()

        // Act
        #expect(throws: Journal.Failure.notSaved) { try corrector.save(halving) }

        // Assert
        song.disk.free()
        #expect(song.saved == SongTempo(foundBPM: 184))
        #expect(song.tempos == [70, 84])
    }

    @Test func aCorrectionIsWorkedOutFromTheTempoSavedNow() throws {
        // Arrange: halved in another window since the song was read
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        try corrector.save(try corrector.saving(.halve, for: song.song))

        // Act
        let confirming = try corrector.saving(nil, for: song.song)

        // Assert
        #expect(confirming.previous == SongTempo(foundBPM: 184, confirmedBPM: 92))
        #expect(confirming.tempo == SongTempo(foundBPM: 184, confirmedBPM: 92))
    }

    @Test func undoPutsTheTempoBack() throws {
        // Arrange
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        let saved = try corrector.save(try corrector.saving(.halve, for: song.song))

        // Act
        _ = try corrector.undo(saved)

        // Assert: estimated again, as found
        #expect(song.saved == SongTempo(foundBPM: 184))
        #expect(song.tempos == [70, 84])
    }

    @Test func whatACorrectionChangesIsSaidBeforeItIsChosen() async throws {
        // Arrange
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)

        // Act
        let moves = try await corrector.moves(ofSong: song.song)

        // Assert
        #expect(moves == TempoCorrector.Moves(bestCleanSpeed: 84.0 / 184, moved: 2))
    }
}
