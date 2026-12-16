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
        let journal = try Journal(storage: .inMemory)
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
        let journal = try Journal(storage: .inMemory)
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
        let journal = try Journal(storage: .inMemory)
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
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)

        // Act
        try journal.addSetlist(named: "Sam's", for: sam, at: Self.noon)

        // Assert
        #expect(try journal.setlists(for: alex).isEmpty)
        #expect(try journal.setlists(for: sam).map(\.name) == ["Sam's"])
    }

    @Test func setlistsAreListedOldestFirstAndCanBeRenamedAndRemoved() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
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
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try journal.addPerson(named: "Alex", role: .student)
        try journal.addSetlist(named: "Friday", for: sam, at: Self.noon)

        // Act
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert
        #expect(try journal.rowCounts()["Setlist"] == 0)
    }

}
