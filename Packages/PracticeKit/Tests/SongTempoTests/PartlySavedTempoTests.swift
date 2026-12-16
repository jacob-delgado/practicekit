import Foundation
import Journal
import Library
import SongTempo
import Testing

/// A tempo saved without its runs moved waits for them: Try Again moves
/// them, and any other change of the song moves them first, as a step of
/// its own, so the runs always move from the tempo saved.
@MainActor
struct PartlySavedTempoTests {
    @Test func aChangeWhileThePartlySavedOneCantFinishIsNotSaved() throws {
        // Arrange: halved, but only the tempo saved; then 120 typed while
        // the disk is full again
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        try song.savePartly(try corrector.saving(.halve, for: song.song), with: corrector)
        let typing = try corrector.saving(.typed(bpm: 120), for: song.song)
        song.fillDisk(lockingTheSong: true)

        // Act
        #expect(throws: Journal.Failure.notSaved) { try corrector.save(typing) }

        // Assert: still halved, its runs waiting to move
        #expect(song.savedTempo == 92)
        #expect(song.tempos == [70, 84])
    }

    @Test func aChangeAfterAPartlySavedOneMovesTheRunsFromTheTempoSaved() throws {
        // Arrange: halved, but only the tempo saved; 120 typed while the
        // disk was full again; then 60 typed with room
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        try song.savePartly(try corrector.saving(.halve, for: song.song), with: corrector)
        let typing = try corrector.saving(.typed(bpm: 120), for: song.song)
        song.fillDisk(lockingTheSong: true)
        #expect(throws: (any Error).self) { try corrector.save(typing) }
        try song.disk.free()
        let slowing = try corrector.saving(.typed(bpm: 60), for: song.song)

        // Act
        try corrector.save(slowing)

        // Assert: halved to 35 and 42, then from 92 to 60
        #expect(song.savedTempo == 60)
        #expect(song.tempos == [23, 27])
    }

    @Test func aPartlySavedChangeFinishedByTheNextIsSaidAsAMoveOfItsOwn() throws {
        // Arrange
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        try song.savePartly(try corrector.saving(.halve, for: song.song), with: corrector)
        let slowing = try corrector.saving(.typed(bpm: 60), for: song.song)

        // Act
        try corrector.save(slowing)

        // Assert: the partly saved change, the runs it moved, then this one
        let moves = corrector.corrections.map { $0.move.map { [$0.change.old, $0.change.new] } }
        #expect(moves == [nil, [184, 92], [92, 60]])
    }

    @Test func tryingAgainWhileTheRunsStillCantMoveSaysItIsStillPartlySaved() throws {
        // Arrange
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        let halving = try corrector.saving(.halve, for: song.song)
        try song.savePartly(halving, with: corrector)
        song.fillDisk()

        // Act
        #expect(throws: LibraryProblems.PartlySaved.self) { try corrector.save(halving) }

        // Assert: the new tempo kept, the runs still to move
        #expect(song.savedTempo == 92)
        #expect(song.tempos == [70, 84])
    }
}
