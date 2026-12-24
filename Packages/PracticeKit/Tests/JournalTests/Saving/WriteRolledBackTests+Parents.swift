import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// A row held in hand across a write rolled back keeps only what is
/// stored: a setlist after a write of its songs refused, or one whose
/// work threw.
extension WriteRolledBackTests {
    @Test func songsWhoseRemovalWasRefusedStayOnTheirSetlist() throws {
        // Arrange
        let store = RefusingStore()
        let (journal, sam) = try Self.journal(on: store)
        let setlist = try journal.addSetlist(named: "Friday", for: sam, at: Self.noon)
        try journal.setSongs([Self.theSong], of: setlist)

        // Act: its songs taken off, refused
        store.refusing { try journal.setSongs([], of: setlist) }

        // Assert: still on it
        #expect(setlist.songIDs == [Self.theSong])

        // Act: renamed
        try journal.rename(setlist, to: "Saturday")

        // Assert: renamed, its song kept
        #expect(try journal.setlists(for: sam).map(\.name) == ["Saturday"])
        #expect(setlist.songIDs == [Self.theSong])
        #expect(try journal.rowCounts()["SetlistEntry"] == 1)
    }

    @Test func aWriteOfSongsThatThrewLeavesItsSetlistsSongsAsTheyWere() throws {
        // Arrange: Friday holding the song; its songs set to the other
        // song and one not in the library, which throws as it is reached
        let store = RefusingStore()
        let (journal, sam) = try Self.journal(on: store)
        let setlist = try journal.addSetlist(named: "Friday", for: sam, at: Self.noon)
        try journal.setSongs([Self.theSong], of: setlist)
        #expect(throws: Journal.Failure.songUnknown) {
            try journal.setSongs([Self.otherSong, SongID()], of: setlist)
        }

        // Act
        try journal.rename(setlist, to: "Saturday")

        // Assert
        #expect(try journal.setlists(for: sam).map(\.name) == ["Saturday"])
        #expect(setlist.songIDs == [Self.theSong])
        #expect(try journal.rowCounts()["SetlistEntry"] == 1)
    }
}
