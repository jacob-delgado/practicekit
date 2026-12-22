import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()
/// The song "Song B" names in these tests.
private let songB = SongID()

@MainActor
struct SongProgressTests {
    private static let start = Date(timeIntervalSince1970: 1_796_342_400)

    /// Whoever holds the journal: how many status changes it heard.
    private final class Holder {
        var heard = 0
    }

    /// The store's next save fails with `failure`, then saves go through.
    private final class Store {
        var failure: (any Error)?

        func save() throws {
            guard let failure else { return }
            self.failure = nil
            throw failure
        }
    }

    private struct DiskFull: Error {}

    /// A journal with a suggestion waiting for Sam's answer.
    private struct Suggested {
        let journal: Journal
        let sam: Person
        let suggestion: ReportSuggestion
    }

    /// A journal knowing Song A, with Sam, and Ms. Lee's suggestion that
    /// Song A is Able to Play waiting for Sam's answer; `holder` hears
    /// every status change after.
    private static func suggested(heardBy holder: Holder) throws -> Suggested {
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.receive(
            ReportSuggestion.Incoming(
                replyItemID: UUID(), author: "Ms. Lee", proposal: .status(.ableToPlay, of: songA)),
            for: sam, sentAt: start)
        let suggestion = try #require(try journal.pendingSuggestions(for: sam).first)
        journal.onSongStatusChange = { holder.heard += 1 }
        return Suggested(journal: journal, sam: sam, suggestion: suggestion)
    }

    @Test func aStatusSetIsHeardByWhoeverHoldsTheJournal() throws {
        // Arrange
        let holder = Holder()
        let suggested = try Self.suggested(heardBy: holder)

        // Act
        try suggested.journal.setStatus(.workingOn, of: songA, for: suggested.sam)

        // Assert
        #expect(holder.heard == 1)
    }

    /// Accepting goes around ``Journal/setStatus(_:of:for:at:)``, so the
    /// journal says so itself, as it does of every status change: no
    /// caller can forget, and every window moves the song.
    @Test func aSuggestedStatusAcceptedIsHeardByWhoeverHoldsTheJournal() throws {
        // Arrange
        let holder = Holder()
        let suggested = try Self.suggested(heardBy: holder)

        // Act
        try suggested.journal.accept(suggested.suggestion, for: suggested.sam)

        // Assert
        #expect(try suggested.journal.statuses(for: suggested.sam) == [songA: .ableToPlay])
        #expect(holder.heard == 1)
    }

    /// Whoever hears a change may write in turn: their write is their
    /// own, after the one heard, and says only a status it changes.
    @Test func aHandlerThatWritesHearsOneChange() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let holder = Holder()
        journal.onSongStatusChange = { [weak journal] in
            holder.heard += 1
            // Bounded, so the test ends were each write heard again.
            guard holder.heard < 4, let journal else { return }
            do {
                try journal.addPerson(named: "Lee \(holder.heard)", role: .student)
            } catch {
                Issue.record(error)
            }
        }

        // Act
        try journal.setStatus(.workingOn, of: songA, for: sam)

        // Assert
        #expect(holder.heard == 1)
    }

    /// A status write whose work throws (a song another window removed)
    /// leaves nothing for the next write, which changes no status, to
    /// announce.
    @Test func aStatusWriteThatThrowsLeavesTheNextWriteUnheard() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let holder = Holder()
        journal.onSongStatusChange = { holder.heard += 1 }
        #expect(throws: (any Error).self) {
            try journal.setStatus(.workingOn, of: SongID(), for: sam)
        }

        // Act
        try journal.addPerson(named: "Lee", role: .student)

        // Assert
        #expect(holder.heard == 0)
    }

    /// A status save the store refuses as invalid is undone, and nobody
    /// hears of it: a change is announced only once saved.
    @Test func aStatusSaveRefusedIsNotHeard() throws {
        // Arrange
        let store = Store()
        let journal = try Journal(storage: .inMemory, beforeSaving: { try store.save() })
        try journal.know(songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let holder = Holder()
        journal.onSongStatusChange = { holder.heard += 1 }
        store.failure = NSError(domain: NSCocoaErrorDomain, code: 1570)

        // Act & Assert
        #expect(throws: Journal.Failure.notSaved) {
            try journal.setStatus(.workingOn, of: songA, for: sam)
        }
        #expect(holder.heard == 0)
        #expect(try journal.statuses(for: sam).isEmpty)
    }

    /// A status save that closes the journal, as on a full disk, is
    /// heard by nobody: the journal's screen says what was lost.
    @Test func aStatusSaveThatClosesTheJournalIsNotHeard() throws {
        // Arrange
        let store = Store()
        let journal = try Journal(storage: .inMemory, beforeSaving: { try store.save() })
        try journal.know(songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let holder = Holder()
        journal.onSongStatusChange = { holder.heard += 1 }
        store.failure = DiskFull()

        // Act & Assert
        #expect(throws: Journal.Failure.closed) {
            try journal.setStatus(.workingOn, of: songA, for: sam)
        }
        #expect(holder.heard == 0)
    }

    @Test func aSuggestedStatusDeclinedChangesNoStatusAndSaysNothing() throws {
        // Arrange
        let holder = Holder()
        let suggested = try Self.suggested(heardBy: holder)

        // Act
        try suggested.journal.decline(suggested.suggestion)

        // Assert
        #expect(try suggested.journal.statuses(for: suggested.sam).isEmpty)
        #expect(holder.heard == 0)
    }

    @Test func eachPersonPlacesSongsInTheirOwnGroups() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)

        // Act
        try journal.setStatus(.workingOn, of: songA, for: sam)
        try journal.setStatus(.wantToLearn, of: songB, for: sam)
        try journal.setStatus(.fullyLearned, of: songA, for: alex)

        // Assert
        #expect(try journal.statuses(for: sam) == [songA: .workingOn, songB: .wantToLearn])
        #expect(try journal.statuses(for: alex) == [songA: .fullyLearned])
    }

    @Test func aPersonsSongsAndPlayingGoWithThem() async throws {
        // Arrange: Sam and Alex each placed Song A and played it
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        for person in [sam, alex] {
            try journal.setStatus(.ableToPlay, of: songA, for: person, at: Self.start)
            try journal.recordPlay(of: songA, for: person, from: Self.start, seconds: 60)
        }

        // Act
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert: Alex's alone remain
        #expect(try journal.rowCounts()["SongProgress"] == 1)
        #expect(try journal.rowCounts()["PlayTime"] == 1)
        #expect(try journal.statuses(for: alex) == [songA: .ableToPlay])
        #expect(try journal.songPracticedLast(for: alex, among: [songA, songB]) == songA)
    }

    @Test func timeOnASongSplitsPracticeFromJustPlaying() async throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 10)], at: Self.start)
        try journal.finish(session, at: Self.start + 600, pausedSeconds: 0)
        try journal.recordPlay(of: songA, for: sam, from: Self.start + 1_000, seconds: 180)
        try journal.recordPlay(of: songB, for: sam, from: Self.start + 2_000, seconds: 999)
        try journal.recordPlay(of: nil, for: sam, from: Self.start + 3_000, seconds: 777)
        let other = try journal.startSession(
            for: sam, song: songB, steps: [(.song, 10)], at: Self.start + 4_000)
        try journal.finish(other, at: Self.start + 4_900, pausedSeconds: 0)

        // Act
        let time = try await journal.time(on: songA, for: sam)

        // Assert
        #expect(time.practiceSeconds == 600)
        #expect(time.playingSeconds == 180)
    }

    @Test func comingBackAfterCanPlayIsARevisit() async throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.recordPlay(of: songA, for: sam, from: Self.start, seconds: 60)
        try journal.setStatus(.ableToPlay, of: songA, for: sam, at: Self.start + 100)
        try journal.setStatus(.fullyLearned, of: songA, for: sam, at: Self.start + 200)

        // Act
        try journal.recordPlay(of: songA, for: sam, from: Self.start + 86_400, seconds: 60)
        try journal.recordPlay(of: songA, for: sam, from: Self.start + 2 * 86_400, seconds: 60)

        // Assert: counted from the first time it could be played
        #expect(try await journal.time(on: songA, for: sam).revisits == 2)
    }

    /// A pause adds its play to the time the player holds, which reads
    /// nothing at play or pause: the sum must be what a read would say.
    @Test(arguments: [(1_500.0, false), (3_000.0, false), (3_000.0, true)])
    func aPlayAddedToTheTimeHeldIsWhatAFreshReadSays(began: Double, counted: Bool) async throws {
        // Arrange: Sam's session on the song and a play of it, then Can
        // Play; his time on it as the player read it
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 10)], at: Self.start)
        try journal.finish(session, at: Self.start + 600, pausedSeconds: 0)
        try journal.recordPlay(of: songA, for: sam, from: Self.start + 1_000, seconds: 120)
        try journal.setStatus(.ableToPlay, of: songA, for: sam, at: Self.start + 2_000)
        let held = try await journal.time(on: songA, for: sam)

        // Act: a play kept at a pause, begun before Can Play or after it,
        // and counted as practice or not
        let play = try #require(
            try journal.recordPlay(of: songA, for: sam, from: Self.start + began, seconds: 90))
        if counted { try journal.countAsPractice(play) }
        let added = held.adding(play)

        // Assert
        #expect(added == (try await journal.time(on: songA, for: sam)))
        #expect(added.revisits == (began > 2_000 ? 1 : 0))
        #expect(added.canPlaySince == Self.start + 2_000)
    }

    @Test func aMomentOfPlayingIsNotRecorded() async throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        try journal.recordPlay(of: songA, for: sam, from: Self.start, seconds: 0.4)

        // Assert
        #expect(try await journal.time(on: songA, for: sam).playingSeconds == 0)
    }

    @Test func eachStatusSaysWhenItWasReached() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setStatus(.workingOn, of: songA, for: sam, at: Self.start)

        // Act: mastered ten days later
        try journal.setStatus(.fullyLearned, of: songA, for: sam, at: Self.start + 864_000)
        let since = try journal.songPlaces(for: sam).statusDates

        // Assert
        #expect(since == [songA: Self.start + 864_000])
    }

    @Test func aSongCanBePlayedFromWhenItReachedAbleToPlayThoughFullyLearnedLater() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setStatus(.workingOn, of: songA, for: sam, at: Self.start)
        try journal.setStatus(.ableToPlay, of: songA, for: sam, at: Self.start + 100)

        // Act
        try journal.setStatus(.fullyLearned, of: songA, for: sam, at: Self.start + 200)

        // Assert
        #expect(try journal.songPlaces(for: sam).canPlayDates == [songA: Self.start + 100])
    }

    @Test func aSongMovedBackAndLearnedAgainCanBePlayedFromTheSecondTime() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setStatus(.ableToPlay, of: songA, for: sam, at: Self.start)
        try journal.setStatus(.workingOn, of: songA, for: sam, at: Self.start + 100)

        // Act
        try journal.setStatus(.ableToPlay, of: songA, for: sam, at: Self.start + 200)

        // Assert: its playing before starts over
        #expect(try journal.songPlaces(for: sam).canPlayDates == [songA: Self.start + 200])
    }

    @Test func revisitsCountFromTheFirstTimeThoughLearnedAgain() async throws {
        // Arrange: played the day after it could be, then moved back
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setStatus(.ableToPlay, of: songA, for: sam, at: Self.start)
        try journal.recordPlay(of: songA, for: sam, from: Self.start + 86_400, seconds: 60)
        try journal.setStatus(.workingOn, of: songA, for: sam, at: Self.start + 2 * 86_400)

        // Act
        try journal.setStatus(.ableToPlay, of: songA, for: sam, at: Self.start + 3 * 86_400)

        // Assert
        #expect(try await journal.time(on: songA, for: sam).revisits == 1)
    }

    @Test func canPlaysDatesNameEverySongThatCanPlayAndNoOther() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setStatus(.ableToPlay, of: songA, for: sam, at: Self.start)
        try journal.setStatus(.workingOn, of: songB, for: sam, at: Self.start)

        // Act
        let places = try journal.songPlaces(for: sam)

        // Assert: Today's learned songs are its songs, read in one fetch,
        // and the places' statuses are the statuses
        #expect(Array(places.canPlayDates.keys) == [songA])
        #expect(Set(places.canPlayDates.keys) == Set(places.statuses.filter(\.value.canPlay).keys))
        #expect(places.statuses == (try journal.statuses(for: sam)))
    }

    @Test func aSongsCanPlayDateIsItsAloneAndNoneOnceMovedOut() throws {
        // Arrange: Song A able to play, then back to working on; Song B
        // able to play later
        let journal = try Journal.inMemory(knowing: songA, songB)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setStatus(.ableToPlay, of: songA, for: sam, at: Self.start)
        try journal.setStatus(.ableToPlay, of: songB, for: sam, at: Self.start + 100)
        try journal.setStatus(.workingOn, of: songA, for: sam, at: Self.start + 200)

        // Act
        let dates = try [songA, songB, SongID()].map { try journal.canPlayDate(of: $0, for: sam) }

        // Assert: as Can Play's dates have them
        #expect(dates == [nil, Self.start + 100, nil])
        #expect(dates[1] == (try journal.songPlaces(for: sam).canPlayDates)[songB])
    }
}
