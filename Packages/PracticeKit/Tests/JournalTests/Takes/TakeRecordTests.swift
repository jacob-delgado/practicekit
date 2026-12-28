import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()
/// The song "Song B" names in these tests.
private let songB = SongID()

/// Each person's takes of a song, kept in the journal: theirs alone to
/// list, hear, change and delete; everyone's only counted.
@MainActor
struct TakeRecordTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)

    /// A take recorded `minutes` after Monday's start.
    private static func take(atMinute minutes: Double) -> TakeFacts {
        TakeFacts(sourceStartStemFrame: 44_100, speed: 0.75, recordedAt: monday + minutes * 60)
    }

    @Test func someoneWhoRecordedNothingHasNoTakes() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let takes = try journal.takes(of: songA, recordedBy: sam)

        // Assert
        #expect(takes.isEmpty)
        #expect(try journal.takeCounts(of: songA, practicing: sam) == TakeCount())
    }

    @Test func takesReadBackOldestFirst() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let later = Self.take(atMinute: 5)
        let earlier = Self.take(atMinute: 1)

        // Act
        try journal.addTake(later, of: songA, recordedBy: sam)
        try journal.addTake(earlier, of: songA, recordedBy: sam)

        // Assert
        #expect(try journal.takes(of: songA, recordedBy: sam) == [earlier, later])
    }

    /// A take keeps the Key it was recorded in and Match Your Tuner's
    /// pull, so it plays along only with the song played the same.
    @Test func aTakeKeepsThePitchItWasRecordedAt() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        var take = Self.take(atMinute: 1)
        take.pitch = PlayedPitch(keyShift: .up(2), tuningCorrectionSemitones: 0.17)

        // Act
        try journal.addTake(take, of: songA, recordedBy: sam)

        // Assert
        #expect(try journal.takes(of: songA, recordedBy: sam).map(\.pitch) == [take.pitch])
    }

    /// What a report offers to share: Sam's takes of every song in its
    /// days, its last moment too, never another's.
    @Test func aPersonsTakesInSomeDaysAreReadOfEverySong() throws {
        // Arrange: Sam's takes of A and B within the first hour, one after
        // it, and Alex's within it
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        let (first, last, after) = (
            Self.take(atMinute: 1), Self.take(atMinute: 60), Self.take(atMinute: 61)
        )
        try journal.addTake(last, of: songB, recordedBy: sam)
        try journal.addTake(first, of: songA, recordedBy: sam)
        try journal.addTake(after, of: songA, recordedBy: sam)
        try journal.addTake(Self.take(atMinute: 2), of: songA, recordedBy: alex)

        // Act
        let read = try journal.takes(
            recordedBy: sam, in: DateInterval(start: Self.monday, duration: 3_600))

        // Assert
        #expect(read.map(\.song) == [songA, songB])
        #expect(read.map(\.take) == [first, last])
    }

    /// Takes kept at one moment read back in one order, by identity,
    /// however they were added.
    @Test func takesOfOneMomentReadBackByIdentity() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        var first = Self.take(atMinute: 1)
        first.id = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        var second = first
        second.id = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000002"))

        // Act
        try journal.addTake(second, of: songA, recordedBy: sam)
        try journal.addTake(first, of: songA, recordedBy: sam)

        // Assert
        #expect(try journal.takes(of: songA, recordedBy: sam) == [first, second])
    }

    @Test func eachPersonListsOnlyTheirOwnTakesOfTheSong() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        let samsTake = Self.take(atMinute: 1)

        // Act
        try journal.addTake(samsTake, of: songA, recordedBy: sam)
        try journal.addTake(Self.take(atMinute: 2), of: songA, recordedBy: alex)
        try journal.addTake(Self.take(atMinute: 3), of: songB, recordedBy: sam)

        // Assert
        #expect(try journal.takes(of: songA, recordedBy: sam) == [samsTake])
    }

    /// Try Again after a take's row wasn't saved writes the same take:
    /// it is kept once, never twice, as given last.
    @Test func aTakeAddedAgainIsKeptOnceAsGiven() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let take = Self.take(atMinute: 1)
        try journal.addTake(take, of: songA, recordedBy: sam)
        var again = take
        again.isHeard = false

        // Act
        try journal.addTake(again, of: songA, recordedBy: sam)

        // Assert
        #expect(try journal.takes(of: songA, recordedBy: sam) == [again])
        #expect(try journal.invariantViolations() == [])
    }

    /// A take is one person's: its identity, which names its sound, is
    /// never kept as someone else's too.
    @Test func aTakeKeptAsSomeoneElsesIsRefused() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        let take = Self.take(atMinute: 1)
        try journal.addTake(take, of: songA, recordedBy: sam)

        // Act & Assert
        #expect(throws: Journal.Failure.takeIdentityInUse) {
            try journal.addTake(take, of: songA, recordedBy: alex)
        }
        #expect(try journal.takes(of: songA, recordedBy: alex).isEmpty)
        #expect(try journal.takes(of: songA, recordedBy: sam) == [take])
        #expect(try journal.invariantViolations() == [])
    }

    /// A take is of one song: its sound is a file in that song's folder.
    @Test func aTakeKeptOfAnotherSongIsRefused() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let take = Self.take(atMinute: 1)
        try journal.addTake(take, of: songA, recordedBy: sam)

        // Act & Assert
        #expect(throws: Journal.Failure.takeIdentityInUse) {
            try journal.addTake(take, of: songB, recordedBy: sam)
        }
        #expect(try journal.takes(of: songB, recordedBy: sam).isEmpty)
        #expect(try journal.takes(of: songA, recordedBy: sam) == [take])
    }

    @Test func aTakeIsHeardOrNotAsItsPersonSays() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        let take = Self.take(atMinute: 1)
        try journal.addTake(take, of: songA, recordedBy: sam)

        // Act
        try journal.setHeard(false, ofTake: take.id, recordedBy: sam)
        try journal.setHeard(true, ofTake: take.id, recordedBy: alex)

        // Assert: Sam's word holds, and Alex's changes nothing of Sam's
        #expect(try journal.takes(of: songA, recordedBy: sam).map(\.isHeard) == [false])
    }

    @Test func aDeletedTakeIsGoneOnlyForItsPerson() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        let first = Self.take(atMinute: 1)
        let second = Self.take(atMinute: 2)
        try journal.addTake(first, of: songA, recordedBy: sam)
        try journal.addTake(second, of: songA, recordedBy: sam)

        // Act
        try journal.deleteTake(first.id, recordedBy: sam)
        try journal.deleteTake(second.id, recordedBy: alex)

        // Assert
        #expect(try journal.takes(of: songA, recordedBy: sam) == [second])
    }

    @Test func takesAreCountedByWhoRecordedThem() throws {
        // Arrange: Sam 2, Alex 1, Kim 2, and Sam 1 of another song
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        let kim = try journal.addPerson(named: "Kim", role: .student)
        for (person, minute) in [(sam, 1.0), (sam, 2), (alex, 3), (kim, 4), (kim, 5)] {
            try journal.addTake(Self.take(atMinute: minute), of: songA, recordedBy: person)
        }
        try journal.addTake(Self.take(atMinute: 6), of: songB, recordedBy: sam)

        // Act
        let counts = try journal.takeCounts(of: songA, practicing: sam)
        let nobodys = try journal.takeCounts(of: songA, practicing: nil)

        // Assert
        #expect(counts == TakeCount(all: 5, yours: 2, others: 3, otherPeople: 2))
        #expect(nobodys == TakeCount(all: 5))
        #expect(try journal.takeCount(recordedBy: sam) == 3)
    }

    /// The takes of someone being removed go with their folder until
    /// the removal deletes them, but are no one else's to be told of.
    @Test func theTakesOfSomeoneBeingRemovedAreNobodys() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.addTake(Self.take(atMinute: 1), of: songA, recordedBy: sam)
        try journal.addTake(Self.take(atMinute: 2), of: songA, recordedBy: alex)

        // Act
        try journal.beginRemoving(alex)

        // Assert
        #expect(try journal.takeCounts(of: songA, practicing: sam) == TakeCount(all: 2, yours: 1))
        #expect(try !journal.othersHaveTakes(of: songA, besides: sam))
    }

    @Test func othersHaveTakesOnlyOnceSomeoneElseRecords() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.addTake(Self.take(atMinute: 1), of: songA, recordedBy: sam)
        let before = try journal.othersHaveTakes(of: songA, besides: sam)

        // Act
        try journal.addTake(Self.take(atMinute: 2), of: songA, recordedBy: alex)

        // Assert
        #expect(!before)
        #expect(try journal.othersHaveTakes(of: songA, besides: sam))
    }

    @Test func aTakeForSomeoneBeingRemovedIsRefused() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addPerson(named: "Alex", role: .student)
        try journal.beginRemoving(sam)

        // Act & Assert
        #expect(throws: Journal.Failure.personBeingRemoved) {
            try journal.addTake(Self.take(atMinute: 1), of: songA, recordedBy: sam)
        }
        #expect(try journal.rowCounts()["TakeRecord"] == 0)
    }

    @Test func aTakeOfASongNotKnownIsRefused() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act & Assert
        #expect(throws: Journal.Failure.songUnknown) {
            try journal.addTake(Self.take(atMinute: 1), of: SongID(), recordedBy: sam)
        }
        #expect(try journal.rowCounts()["TakeRecord"] == 0)
    }

    /// A take kept before their removal began is theirs as it was: the
    /// refusal holds for a take kept already, added again.
    @Test func aTakeKeptForSomeoneBeingRemovedIsNotChanged() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addPerson(named: "Alex", role: .student)
        let take = Self.take(atMinute: 1)
        try journal.addTake(take, of: songA, recordedBy: sam)
        try journal.beginRemoving(sam)
        var again = take
        again.isHeard = false

        // Act & Assert
        #expect(throws: Journal.Failure.personBeingRemoved) {
            try journal.addTake(again, of: songA, recordedBy: sam)
        }
        #expect(try journal.takes(of: songA, recordedBy: sam) == [take])
    }

    /// A song in the Trash takes no take, though one of it was kept
    /// before it went.
    @Test func aTakeKeptOfASongInTheTrashIsNotChanged() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let take = Self.take(atMinute: 1)
        try journal.addTake(take, of: songA, recordedBy: sam)
        try journal.moveToTrash(songA, to: URL(filePath: "/Trash/Song A"))
        var again = take
        again.isHeard = false

        // Act & Assert
        #expect(throws: Journal.Failure.songUnknown) {
            try journal.addTake(again, of: songA, recordedBy: sam)
        }
        #expect(try journal.takes(of: songA, recordedBy: sam) == [take])
    }

    /// Someone removed stays on record once their rows are gone, with
    /// their name and when they went, so their takes' files can be swept
    /// from every song's folder up to then, and a song's that couldn't be
    /// said as theirs. The people removed are in the order they went.
    @Test func someoneRemovedStaysOnRecordWithTheirName() async throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try journal.addPerson(named: "Kim", role: .student)
        try journal.addTake(Self.take(atMinute: 1), of: songA, recordedBy: sam)
        let samRemoved = RemovedPersonFacts(id: sam.id, name: "Sam", removedAt: Self.monday)
        let alexRemoved = RemovedPersonFacts(
            id: alex.id, name: "Alex", removedAt: Self.monday + 60)

        // Act: begin
        try journal.beginRemoving(alex, at: Self.monday + 60)
        try journal.beginRemoving(sam, at: Self.monday)

        // Assert: on record as they go
        #expect(try journal.removedPeople() == [samRemoved, alexRemoved])

        // Act: their rows deleted
        try await journal.continueRemoval()

        // Assert: still on record, their takes gone
        #expect(try journal.removedPeople() == [samRemoved, alexRemoved])
        #expect(try journal.rowCounts()["TakeRecord"] == 0)
    }

    /// Once the sweep has deleted every take of someone removed, their
    /// name goes: they stay on record, nameless, from when they went, as a
    /// take of theirs can turn up after. Everyone else keeps theirs.
    @Test func aRemovedPersonsNameGoesOnceTheirTakesAreSwept() async throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        let kim = try journal.addPerson(named: "Kim", role: .student)
        try journal.beginRemoving(sam, at: Self.monday)
        try journal.beginRemoving(alex, at: Self.monday + 60)
        try await journal.continueRemoval()

        // Act
        try journal.forgetName(ofRemoved: sam.id)
        try journal.forgetName(ofRemoved: kim.id)

        // Assert
        #expect(
            try journal.removedPeople() == [
                RemovedPersonFacts(id: sam.id, name: nil, removedAt: Self.monday),
                RemovedPersonFacts(id: alex.id, name: "Alex", removedAt: Self.monday + 60),
            ])
        #expect(try journal.people().map(\.name) == ["Kim"])
    }
}
