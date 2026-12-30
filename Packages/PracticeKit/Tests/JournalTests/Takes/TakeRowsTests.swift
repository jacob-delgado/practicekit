import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// Each take's row, written as its sound is saved: kept, waiting for a
/// journal to open, or refused, its sound deleted only for someone
/// removed.
@MainActor
struct TakeRowsTests {
    /// The sounds the rows look for and delete, by their file.
    @MainActor
    private final class Sounds {
        var present: Set<URL> = []
        var deleted: [URL] = []

        func rows() -> TakeRows {
            TakeRows(
                deleteSound: { [unowned self] in
                    deleted.append($0)
                    present.remove($0)
                },
                soundExists: { [unowned self] in present.contains($0) },
                reportingRefusal: TakeRowsTests.unexpected)
        }
    }

    /// A save that fails, as on a full disk, while `isFull`.
    private final class Disk {
        var isFull = false
        struct Full: Error {}
    }

    /// A refusal no test here expects, recorded as an issue.
    fileprivate static func unexpected(_ refusal: Journal.Failure) {
        Issue.record("Refused: \(refusal)")
    }

    /// `person`'s take of Song A, its sound in `sounds`.
    private static func take(of person: Person, in sounds: Sounds) -> SavedTake {
        let facts = TakeFacts(sourceStartStemFrame: 44_100, speed: 0.75, recordedAt: .now)
        let sound = URL(filePath: "/Users/sam/Music/PracticeKit/Songs/A/takes/\(facts.id).flac")
        sounds.present.insert(sound)
        return SavedTake(
            person: person.id, song: songA, songName: "Song A", facts: facts, sound: sound)
    }

    /// A take whose ID is another's already, which the app never makes,
    /// is refused as a mistake, not said as let go by a journal that
    /// doesn't know its recorder, which would be untrue; its sound stays.
    @Test func aTakeRowTheAppRulesOutIsRefusedAsAMistake() throws {
        // Arrange: Sam's take kept, then Alex's under its ID
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        let sounds = Sounds()
        let rows = sounds.rows()
        rows.opened(journal)
        let sams = Self.take(of: sam, in: sounds)
        #expect(rows.save(sams) == .kept)
        let alexs = SavedTake(
            person: alex.id, song: songA, songName: "Song A", facts: sams.facts,
            sound: sams.sound)

        // Act
        let outcome = rows.save(alexs)

        // Assert
        #expect(outcome == .refused(.takeIdentityInUse))
        #expect(sounds.present.contains(sams.sound))
    }

    @Test func aTakeSavedWithTheJournalOpenIsKept() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let sounds = Sounds()
        let rows = sounds.rows()
        rows.opened(journal)
        let take = Self.take(of: sam, in: sounds)

        // Act
        let outcome = rows.save(take)

        // Assert
        #expect(outcome == .kept)
        #expect(try journal.takes(of: songA, recordedBy: sam) == [take.facts])
        #expect(rows.waiting.isEmpty)
    }

    /// A take saved as the journal closed, its save failing, waits and is
    /// kept by the journal opened afresh: a take recorded in one window
    /// while another's save failed gets its row after Try Again.
    @Test func aTakeWhoseSaveFailedIsKeptByTheJournalOpenedAfresh() throws {
        // Arrange: Sam's journal, then a disk that fills
        let folder = try TemporaryFolder()
        let disk = Disk()
        let closing = try Journal(storage: .folder(folder.journal)) {
            if disk.isFull { throw Disk.Full() }
        }
        try closing.know(songA)
        let sam = try closing.addPerson(named: "Sam", role: .student)
        let sounds = Sounds()
        let rows = sounds.rows()
        rows.opened(closing)
        let take = Self.take(of: sam, in: sounds)
        disk.isFull = true

        // Act: saved as the journal closes
        let outcome = rows.save(take)

        // Assert: waiting
        #expect(outcome == .waiting)
        #expect(rows.waiting == [take])

        // Act: Try Again opens the journal afresh, room made
        let reopened = try Journal(storage: .folder(folder.journal))
        rows.opened(reopened)
        rows.writeWaiting()

        // Assert: kept there
        let samAgain = try #require(try reopened.people().first)
        #expect(try reopened.takes(of: songA, recordedBy: samAgain) == [take.facts])
        #expect(rows.waiting.isEmpty)
        #expect(sounds.deleted.isEmpty)
    }

    @Test func aTakeSavedBeforeAnyJournalOpensWaitsForOne() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let sounds = Sounds()
        let rows = sounds.rows()
        let take = Self.take(of: sam, in: sounds)

        // Act
        let outcome = rows.save(take)
        rows.opened(journal)
        rows.writeWaiting()

        // Assert
        #expect(outcome == .waiting)
        #expect(try journal.takes(of: songA, recordedBy: sam) == [take.facts])
    }

    @Test func aTakeOfSomeoneBeingRemovedIsRefusedAndItsSoundDeleted() throws {
        // Arrange: Sam's removal begun as the take was saved
        let journal = try Journal.inMemory(knowing: songA)
        _ = try journal.addPerson(named: "Alex", role: .student)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let sounds = Sounds()
        let rows = sounds.rows()
        rows.opened(journal)
        let take = Self.take(of: sam, in: sounds)
        try journal.beginRemoving(sam)

        // Act
        let outcome = rows.save(take)

        // Assert
        #expect(outcome == .recorderRemoved)
        #expect(sounds.deleted == [take.sound])
        #expect(try journal.takeCount(recordedBy: sam) == 0)
    }

    /// A take waiting as its recorder was removed is refused once the
    /// journal opens, and its sound deleted.
    @Test func aWaitingTakeOfSomeoneRemovedSinceIsRefusedAndItsSoundDeleted() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        _ = try journal.addPerson(named: "Alex", role: .student)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let sounds = Sounds()
        let rows = sounds.rows()
        let take = Self.take(of: sam, in: sounds)
        _ = rows.save(take)
        try journal.beginRemoving(sam)

        // Act
        rows.opened(journal)
        rows.writeWaiting()

        // Assert
        #expect(rows.waiting.isEmpty)
        #expect(sounds.deleted == [take.sound])
    }

    @Test func aTakeOfASongGoneToTheTrashIsRefusedItsSoundKept() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let sounds = Sounds()
        let rows = sounds.rows()
        rows.opened(journal)
        let take = Self.take(of: sam, in: sounds)
        try journal.moveToTrash(songA, to: URL(filePath: "/Users/sam/.Trash/A"))

        // Act
        let outcome = rows.save(take)

        // Assert: waiting for its song, not for a journal
        #expect(outcome == .songGone)
        #expect(sounds.deleted.isEmpty)
        #expect(rows.waiting.isEmpty)
        #expect(rows.waitingForSongs == [take])
    }

    /// A take saved as its song went to the Trash is listed once the
    /// song is put back, its row kept meanwhile, as it was recorded: its
    /// sound went to the Trash with the song, and came back with it.
    @Test func aTakeOfASongGoneToTheTrashIsListedOnceItIsPutBack() throws {
        // Arrange: Sam's take saved as Song A went to the Trash
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let sounds = Sounds()
        let rows = sounds.rows()
        rows.opened(journal)
        let take = Self.take(of: sam, in: sounds)
        try journal.moveToTrash(songA, to: URL(filePath: "/Users/sam/.Trash/A"))
        #expect(rows.save(take) == .songGone)

        // Act
        try journal.putBack(songA)

        // Assert: listed, no longer waiting
        #expect(try journal.takes(of: songA, recordedBy: sam) == [take.facts])
        #expect(rows.waitingForSongs.isEmpty)
    }

    /// A song dragged back from the Trash in Finder is found by the next
    /// read of the library, and a take saved as it went is listed then.
    @Test func aTakeOfASongGoneToTheTrashIsListedOnceAReadFindsItBack() throws {
        // Arrange: Sam's take saved as Song A went to the Trash
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let sounds = Sounds()
        let rows = sounds.rows()
        rows.opened(journal)
        let take = Self.take(of: sam, in: sounds)
        try journal.moveToTrash(songA, to: URL(filePath: "/Users/sam/.Trash/A"))
        #expect(rows.save(take) == .songGone)

        // Act: a read begun after the move finds the song's folder
        try journal.syncSongs([songA], scanStartedAt: .now + 1)

        // Assert
        #expect(try journal.takes(of: songA, recordedBy: sam) == [take.facts])
    }

    /// A take saved after Start Over opened a journal that doesn't know
    /// who recorded it is let go, its sound kept, and said as one let go
    /// as it waited is.
    @Test func aTakeOfSomeoneTheJournalDoesntKnowIsLetGoAndSaid() throws {
        // Arrange
        let recordedUnder = try Journal.inMemory(knowing: songA)
        let sam = try recordedUnder.addPerson(named: "Sam", role: .student)
        let opened = try Journal.inMemory(knowing: songA)
        _ = try opened.addPerson(named: "Alex", role: .student)
        let sounds = Sounds()
        let rows = sounds.rows()
        rows.opened(opened)
        let take = Self.take(of: sam, in: sounds)

        // Act
        let outcome = rows.save(take)

        // Assert
        guard case .notKept(let unlisted) = outcome else {
            Issue.record("Kept, or refused for another reason: \(outcome)")
            return
        }
        #expect(unlisted.sounds == [take.sound])
        #expect(unlisted.sentence.hasPrefix("A take you recorded before starting over"))
        #expect(sounds.present.contains(take.sound))
    }

    /// The journal opened afresh doesn't know whoever recorded a take
    /// waiting, as one Start Over made meanwhile knows no one: the take
    /// is let go, and its sound stays.
    @Test func aWaitingTakeOfSomeoneTheJournalDoesntKnowIsLetGoItsSoundKept() throws {
        // Arrange
        let recordedUnder = try Journal.inMemory(knowing: songA)
        let sam = try recordedUnder.addPerson(named: "Sam", role: .student)
        let opened = try Journal.inMemory(knowing: songA)
        _ = try opened.addPerson(named: "Alex", role: .student)
        let sounds = Sounds()
        let rows = sounds.rows()
        let take = Self.take(of: sam, in: sounds)
        _ = rows.save(take)

        // Act
        rows.opened(opened)
        let unlisted = rows.writeWaiting()

        // Assert
        #expect(rows.waiting.isEmpty)
        #expect(unlisted?.sounds == [take.sound])
        #expect(sounds.deleted.isEmpty)
        #expect(sounds.present.contains(take.sound))
    }

    /// A waiting take whose sound isn't found as the journal opens, on a
    /// drive not connected or in a folder in the Trash, is kept all the
    /// same: listed as missing, it shows again once its sound is back,
    /// where let go it would never be listed again.
    @Test func aWaitingTakeWhoseSoundIsntFoundIsKept() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let sounds = Sounds()
        let rows = sounds.rows()
        let take = Self.take(of: sam, in: sounds)
        _ = rows.save(take)
        sounds.present.remove(take.sound)

        // Act
        rows.opened(journal)
        let unlisted = rows.writeWaiting()

        // Assert
        #expect(rows.waiting.isEmpty)
        #expect(unlisted == nil)
        #expect(try journal.takes(of: songA, recordedBy: sam) == [take.facts])
    }

    /// One the journal lets go, whose sound isn't found either, isn't
    /// named: there's no recording to show in Finder.
    @Test func aWaitingTakeLetGoWhoseSoundIsntFoundIsntNamed() throws {
        // Arrange
        let recordedUnder = try Journal.inMemory(knowing: songA)
        let sam = try recordedUnder.addPerson(named: "Sam", role: .student)
        let opened = try Journal.inMemory(knowing: songA)
        let sounds = Sounds()
        let rows = sounds.rows()
        let take = Self.take(of: sam, in: sounds)
        _ = rows.save(take)
        sounds.present.remove(take.sound)

        // Act
        rows.opened(opened)
        let unlisted = rows.writeWaiting()

        // Assert
        #expect(rows.waiting.isEmpty)
        #expect(unlisted == nil)
    }

    /// Start Over: a new journal, which knows no one and no song, lets
    /// the takes waiting go, their sounds kept, and names them, for the
    /// window to say so with Show in Finder.
    @Test(arguments: [
        (
            1,
            "A take you recorded before starting over won't be listed. Its recording is still "
                + "in its song's folder: click Show in Finder to see it, then press Space to "
                + "listen."
        ),
        (
            2,
            "Two takes you recorded before starting over won't be listed. Their recordings are "
                + "still in their songs' folders: click Show in Finder to see them, then press "
                + "Space to listen to one."
        ),
    ])
    func takesANewJournalLetsGoAreNamedTheirSoundsKept(count: Int, said: String) throws {
        // Arrange
        let recordedUnder = try Journal.inMemory(knowing: songA)
        let sam = try recordedUnder.addPerson(named: "Sam", role: .student)
        let sounds = Sounds()
        let rows = sounds.rows()
        let takes = (0..<count).map { _ in Self.take(of: sam, in: sounds) }
        for take in takes { _ = rows.save(take) }

        // Act
        rows.opened(try Journal(storage: .inMemory))
        let unlisted = rows.writeWaiting()

        // Assert
        #expect(unlisted?.sounds == takes.map(\.sound))
        #expect(unlisted?.sentence == said)
        #expect(rows.waiting.isEmpty)
        #expect(sounds.deleted.isEmpty)
    }
}

/// Which takes waiting for their songs Quit asks about.
extension TakeRowsTests {
    /// A take waiting for its song in the Trash is asked about at Quit only
    /// while the Trash holds the song's folder, which Put Back can bring
    /// back: the Trash emptied in Finder, the song and the take's sound
    /// are gone for good, and nothing could list the take again.
    @Test(arguments: [false, true])
    func aTakeWaitsForItsSongOnlyWhileTheTrashHoldsIt(isEmptied: Bool) async throws {
        // Arrange: Sam's take saved as Song A went to the Trash
        let folder = try TemporaryFolder()
        let inTrash = folder.beside("Song A")
        try FileManager.default.createDirectory(at: inTrash, withIntermediateDirectories: true)
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let sounds = Sounds()
        let rows = sounds.rows()
        rows.opened(journal)
        let take = Self.take(of: sam, in: sounds)
        try journal.moveToTrash(songA, to: inTrash)
        try #require(rows.save(take) == .songGone)
        if isEmptied { try FileManager.default.removeItem(at: inTrash) }

        // Act
        let waiting = try await rows.waitingForSongsStillInTheTrash()

        // Assert
        #expect(waiting == (isEmptied ? [] : [take]))
    }
}
