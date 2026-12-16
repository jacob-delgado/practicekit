import Foundation
import Journal
import Library
import SongTempo
import Testing

/// A run kept outside the journal (a session's first run, a rep whose save
/// failed and is tried again) moves as the journal moved the runs played
/// with it, read at the moment it is asked for: a Try Again that saves a
/// correction and then the rep sees the correction.
@MainActor
struct KeptTempoTests {
    /// A run played a minute ago.
    private static let aMinuteAgo = Date.now - 60

    @Test func aRunPlayedBeforeACorrectionMovesWithIt() throws {
        // Arrange
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        try corrector.save(try corrector.saving(.halve, for: song.song))

        // Act
        let kept = corrector.tempo(70, ofSong: song.song.relativePath, playedAt: Self.aMinuteAgo)

        // Assert: as the journal's run at 70 moved
        #expect(kept == 35)
        #expect(song.tempos.first == kept)
    }

    @Test func aRunPlayedAfterACorrectionStays() throws {
        // Arrange
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        try corrector.save(try corrector.saving(.halve, for: song.song))

        // Act
        let kept = corrector.tempo(46, ofSong: song.song.relativePath, playedAt: .now + 60)

        // Assert
        #expect(kept == 46)
    }

    @Test func anotherSongsCorrectionLeavesItAsItWas() throws {
        // Arrange: Harbor Road halved, then Morning Light doubled, as one
        // Try Again saves both
        let harborRoad = try PlayedSong()
        let morningLight = try PlayedSong(name: "Morning Light", tempoBPM: 60)
        defer {
            harborRoad.remove()
            morningLight.remove()
        }
        let corrector = TempoCorrector(journal: harborRoad.journal)
        try corrector.save(try corrector.saving(.halve, for: harborRoad.song))
        try corrector.save(try corrector.saving(.double, for: morningLight.song))

        // Act
        let kept = corrector.tempo(
            70, ofSong: harborRoad.song.relativePath, playedAt: Self.aMinuteAgo)

        // Assert: halved, and not doubled
        #expect(kept == 35)
    }

    @Test func anUndoPutsItBackExactly() throws {
        // Arrange: 91 halves to 46 (rounded), which would double back to 92
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        let saved = try corrector.save(try corrector.saving(.halve, for: song.song))
        try corrector.undo(saved)

        // Act
        let kept = corrector.tempo(91, ofSong: song.song.relativePath, playedAt: Self.aMinuteAgo)

        // Assert
        #expect(kept == 91)
    }

    @Test func aRunPlayedAtTheCorrectedTempoMovesBackWithAnUndo() throws {
        // Arrange: halved, a run played at 46 of 92, then undone
        let song = try PlayedSong()
        defer { song.remove() }
        let corrector = TempoCorrector(journal: song.journal)
        let saved = try corrector.save(try corrector.saving(.halve, for: song.song))
        let playedAt = Date.now
        try corrector.undo(saved)

        // Act
        let kept = corrector.tempo(46, ofSong: song.song.relativePath, playedAt: playedAt)

        // Assert: as the journal moves a run played since the change
        #expect(kept == 92)
    }
}
