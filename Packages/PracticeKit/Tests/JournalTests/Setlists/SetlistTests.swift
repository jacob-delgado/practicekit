import Foundation
@_spi(JournalInvariants) import Journal
import Observation
import PracticeVocabulary
import Synchronization
import Testing

@MainActor
struct SetlistTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    @Test func aSetlistKeepsItsSongsInOrderRepeatsIncluded() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let setlist = try journal.addSetlist(named: "Friday", for: sam, at: Self.noon)

        let songA = SongID()
        let songB = SongID()
        try journal.know(songA, songB)

        // Act
        try journal.setSongs([songB, songA, songB], of: setlist)

        // Assert
        let saved = try #require(try journal.setlists(for: sam).first)
        #expect(saved.songIDs == [songB, songA, songB])
    }

    @Test func aSetlistsSongsSetAgainTakeThePlaceOfTheOldOnes() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let setlist = try journal.addSetlist(named: "Friday", for: sam, at: Self.noon)
        let songA = SongID()
        let songB = SongID()
        try journal.know(songA, songB)
        try journal.setSongs([songA, songB, songA], of: setlist)

        // Act
        try journal.setSongs([songB], of: setlist)

        // Assert
        #expect(try journal.setlists(for: sam).first?.songIDs == [songB])
    }

    @Test func theSetlistWrittenToReadsItsNewSongsAtOnce() throws {
        // Arrange: Friday holding A, read
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let setlist = try journal.addSetlist(named: "Friday", for: sam, at: Self.noon)
        let songA = SongID()
        let songB = SongID()
        try journal.know(songA, songB)
        try journal.setSongs([songA], of: setlist)
        let heard = Mutex(false)
        withObservationTracking {
            _ = setlist.songIDs
        } onChange: {
            heard.withLock { $0 = true }
        }

        // Act
        try journal.setSongs([songA, songB], of: setlist)

        // Assert: the same setlist, not read again, says so, and told
        // whoever read its songs
        #expect(setlist.songIDs == [songA, songB])
        #expect(heard.withLock { $0 })
    }

    @Test func eachPersonHasTheirOwnSetlists() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)

        // Act
        try journal.addSetlist(named: "Sam's", for: sam, at: Self.noon)

        // Assert
        #expect(try journal.setlists(for: alex).isEmpty)
        #expect(try journal.setlists(for: sam).map(\.name) == ["Sam's"])
    }

    /// A song moved to the Trash stays in a setlist, which can still be
    /// changed around it: it may come back by Put Back.
    @Test func aSetlistHoldingASongInTheTrashCanStillBeChanged() throws {
        // Arrange: Friday holding A, B and C, with A and B in the Trash
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let setlist = try journal.addSetlist(named: "Friday", for: sam, at: Self.noon)
        let (songA, songB, songC, songD) = (SongID(), SongID(), SongID(), SongID())
        try journal.know(songA, songB, songC, songD)
        try journal.setSongs([songA, songB, songC], of: setlist)
        for song in [songA, songB] {
            try journal.moveToTrash(song, to: URL(filePath: "/Trash/\(song.uuid)"))
        }

        // Act: C moved up, D added, and A taken out
        try journal.setSongs([songC, songB, songD], of: setlist)

        // Assert
        #expect(setlist.songIDs == [songC, songB, songD])
    }

    /// Only a song in the library may be added: one in the Trash, not in
    /// the setlist yet, is refused.
    @Test func aSongInTheTrashCantBeAddedToASetlist() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let setlist = try journal.addSetlist(named: "Friday", for: sam, at: Self.noon)
        let (songA, songB) = (SongID(), SongID())
        try journal.know(songA, songB)
        try journal.setSongs([songA], of: setlist)
        try journal.moveToTrash(songB, to: URL(filePath: "/Trash/B"))

        // Act & Assert
        #expect(throws: Journal.Failure.songUnknown) {
            try journal.setSongs([songA, songB], of: setlist)
        }
        #expect(setlist.songIDs == [songA])
    }

    @Test func setlistsAreListedOldestFirstAndCanBeRenamedAndRemoved() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let second = try journal.addSetlist(named: "Second", for: sam, at: Self.noon + 60)
        let first = try journal.addSetlist(named: "First", for: sam, at: Self.noon)

        // Act
        try journal.rename(first, to: "Warm-up")
        try journal.remove(second)

        // Assert
        #expect(try journal.setlists(for: sam).map(\.name) == ["Warm-up"])
    }

    @Test func setlistsGoWithThePerson() async throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try journal.addPerson(named: "Alex", role: .student)
        try journal.addSetlist(named: "Friday", for: sam, at: Self.noon)

        // Act
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert
        #expect(try journal.rowCounts()["Setlist"] == 0)
    }

    /// A write of a setlist's songs that was rolled back leaves them as
    /// they were: the entries it inserted are in no list.
    @Test func aSetlistWriteRolledBackLeavesItsSongsAsTheyWere() throws {
        // Arrange: Friday holding A
        let store = RefusingStore()
        let journal = try store.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let setlist = try journal.addSetlist(named: "Friday", for: sam, at: Self.noon)
        let (songA, songB) = (SongID(), SongID())
        try journal.know(songA, songB)
        try journal.setSongs([songA], of: setlist)

        // Act
        store.refusing { try journal.setSongs([songB, songA], of: setlist) }

        // Assert
        #expect(setlist.songIDs == [songA])
    }

    /// A setlist whose removal was refused keeps its songs, and the
    /// write after it saves: its rollback puts back the setlist and the
    /// entries its delete took with it.
    @Test func aSetlistWhoseRemovalWasRefusedKeepsItsSongs() throws {
        // Arrange: Friday holding A and B; its removal refused
        let store = RefusingStore()
        let journal = try store.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let setlist = try journal.addSetlist(named: "Friday", for: sam, at: Self.noon)
        let (songA, songB) = (SongID(), SongID())
        try journal.know(songA, songB)
        try journal.setSongs([songA, songB], of: setlist)
        store.refusing { try journal.remove(setlist) }

        // Act
        try journal.rename(setlist, to: "Saturday")

        // Assert
        #expect(try journal.setlists(for: sam).map(\.name) == ["Saturday"])
        #expect(setlist.songIDs == [songA, songB])
        #expect(try journal.rowCounts()["SetlistEntry"] == 2)
    }

    /// Songs set after a write of them was rolled back take the place of
    /// those kept, as Try Again sets them: nothing the rolled-back write
    /// inserted is deleted or kept.
    @Test func songsSetAgainAfterAWriteRolledBackTakeThePlaceOfTheKeptOnes() throws {
        // Arrange: Friday holding A; B then A refused
        let store = RefusingStore()
        let journal = try store.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let setlist = try journal.addSetlist(named: "Friday", for: sam, at: Self.noon)
        let (songA, songB) = (SongID(), SongID())
        try journal.know(songA, songB)
        try journal.setSongs([songA], of: setlist)
        store.refusing { try journal.setSongs([songB, songA], of: setlist) }

        // Act
        try journal.setSongs([songB], of: setlist)

        // Assert
        #expect(setlist.songIDs == [songB])
        #expect(try journal.rowCounts()["SetlistEntry"] == 1)
    }
}
