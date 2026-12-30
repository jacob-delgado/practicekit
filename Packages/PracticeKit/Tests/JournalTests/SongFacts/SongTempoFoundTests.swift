import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The tempo found in a song: as import found it, or, where it found
/// none, the tempo of the beats the player finds in its drums.
@MainActor
struct SongTempoFoundTests {
    /// A song as import finds it, with no tempo.
    private static func found(_ id: SongID) -> FoundSong {
        FoundSong(id: id, title: "Harbor Road", recordingSeconds: 214.5, stemsID: UUID())
    }

    /// A song whose tempo import didn't find keeps the one its beats show
    /// as found, an estimate, so everything that reads its tempo agrees.
    @Test func aSongWithNoTempoFoundKeepsTheOneItsBeatsShow() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let song = SongID()
        try journal.begin(Self.found(song))
        try journal.finish(song)

        // Act
        let kept = try journal.keepFoundTempo(119.6, ofSong: song)

        // Assert
        #expect(kept)
        #expect(try journal.songs(withIDs: [song])[song]?.tempo == SongTempo(foundBPM: 119.6))
    }

    /// A song a person gave a tempo, none having been found, keeps theirs
    /// alone: the tempos Song Tempo offers are worked out from it, never
    /// from beats found since.
    @Test func aSongAPersonGaveATempoKeepsNoTempoFound() throws {
        // Arrange: none found, and 46 set
        let journal = try Journal.inMemory()
        let song = SongID()
        try journal.begin(Self.found(song))
        try journal.finish(song)
        try journal.confirmTempo(46, ofSong: song)

        // Act: opened again, its beats at 92
        let kept = try journal.keepFoundTempo(92, ofSong: song)

        // Assert
        #expect(!kept, "nothing kept, so nothing for the player to show or say")
        #expect(try journal.songs(withIDs: [song])[song]?.tempo == SongTempo(confirmedBPM: 46))
    }

    /// The beats' tempo is kept only where none was found: the tempo
    /// import found stays, and a person's confirmed tempo stays its full
    /// speed.
    @Test func aTempoFoundAtImportStaysWhateverTheBeatsShow() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let song = SongID()
        var found = Self.found(song)
        found.foundTempoBPM = 91.6
        try journal.begin(found)
        try journal.finish(song)
        try journal.confirmTempo(46, ofSong: song)

        // Act
        let kept = try journal.keepFoundTempo(120, ofSong: song)

        // Assert
        #expect(!kept)
        #expect(
            try journal.songs(withIDs: [song])[song]?.tempo
                == SongTempo(foundBPM: 91.6, confirmedBPM: 46))
    }

    @Test func aSongTheJournalDoesntHaveReadyKeepsNoTempoFound() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let song = SongID()
        try journal.begin(Self.found(song))

        // Act & Assert
        #expect(throws: Journal.Failure.songUnknown) {
            try journal.keepFoundTempo(120, ofSong: song)
        }
    }
}
