import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song these tests' takes are of.
private let harborRoad = SongID()

/// A take's Delete, and Edit › Undo of it, keep every recording listed:
/// the recording goes before the row, and comes back after it.
@MainActor
struct TakeDeletionTests {
    /// The take's recording as the test's own Trash moves it: where it
    /// is, and what the journal listed at each move.
    @MainActor
    private final class Recording {
        let inTrash = URL(filePath: "/Users/sam/.Trash/take.flac")
        var isInSong = true
        var isInTrash = false
        var listedAtEachMove: [Bool] = []
        let listed: () throws -> Bool

        init(listed: @escaping () throws -> Bool) {
            self.listed = listed
        }

        func moveToTrash() throws -> URL? {
            listedAtEachMove.append(try listed())
            (isInSong, isInTrash) = (false, true)
            return inTrash
        }

        func putBack(_ trashed: URL) throws -> Bool {
            listedAtEachMove.append(try listed())
            guard isInTrash, trashed == inTrash else { return false }
            (isInSong, isInTrash) = (true, false)
            return true
        }

        func delete() throws {
            listedAtEachMove.append(try listed())
            isInSong = false
        }
    }

    /// A save that fails, as on a full disk, while `isFull`.
    private final class Disk {
        var isFull = false
        struct Full: Error {}
    }

    /// Sam's take of Harbor Road, kept, its deletion and its recording,
    /// watched.
    private struct Kept {
        let take: TakeFacts
        let deletion: TakeDeletion
        let recording: Recording
    }

    /// Sam's take of Harbor Road kept in `journal`.
    private static func keepTake(in journal: Journal) throws -> Kept {
        try journal.know(harborRoad)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let take = TakeFacts(sourceStartStemFrame: 0, speed: 1, recordedAt: .now)
        try journal.addTake(take, of: harborRoad, recordedBy: sam)
        let recording = Recording {
            try journal.takes(of: harborRoad, recordedBy: sam).contains { $0.id == take.id }
        }
        return Kept(
            take: take, deletion: TakeDeletion(recordedBy: sam, in: journal),
            recording: recording)
    }

    @Test func aTakesRecordingGoesToTheTrashBeforeItsRow() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let kept = try Self.keepTake(in: journal)
        let (take, deletion, recording) = (kept.take, kept.deletion, kept.recording)

        // Act
        let deleted = try deletion.trash(
            take, by: recording.moveToTrash, puttingBackBy: recording.putBack)

        // Assert: moved while listed, then the row gone
        #expect(recording.listedAtEachMove == [true])
        #expect(try !recording.listed())
        #expect(recording.isInTrash)
        #expect(deleted.facts == take)
        #expect(deleted.trashed == recording.inTrash)
    }

    /// A recording that can't go to the Trash, as in a locked folder,
    /// keeps its take listed, and says why.
    @Test func aRecordingThatCantGoKeepsItsTakeListed() throws {
        // Arrange
        struct Locked: Error {}
        let journal = try Journal.inMemory()
        let kept = try Self.keepTake(in: journal)
        let (take, deletion, recording) = (kept.take, kept.deletion, kept.recording)

        // Act & Assert
        #expect(throws: Locked.self) {
            try deletion.trash(take, by: { throw Locked() }, puttingBackBy: recording.putBack)
        }
        #expect(try recording.listed())
    }

    /// A delete the journal refuses, as a full disk does, gets the
    /// recording back from the Trash: the take stays listed and plays.
    @Test func aRowTheJournalRefusesGetsItsRecordingBack() throws {
        // Arrange
        let folder = try TemporaryFolder()
        let disk = Disk()
        let journal = try Journal(storage: .folder(folder.journal)) {
            if disk.isFull { throw Disk.Full() }
        }
        let kept = try Self.keepTake(in: journal)
        let (take, deletion, recording) = (kept.take, kept.deletion, kept.recording)
        disk.isFull = true

        // Act
        #expect(throws: (any Error).self) {
            try deletion.trash(take, by: recording.moveToTrash, puttingBackBy: recording.putBack)
        }

        // Assert: back where it was, its row kept
        #expect(recording.isInSong)
        #expect(!recording.isInTrash)
        let reopened = try Journal(storage: .folder(folder.journal))
        let sam = try #require(try reopened.people().first)
        #expect(try reopened.takes(of: harborRoad, recordedBy: sam) == [take])
    }

    /// Undo adds the row first, then the recording, so a recording that
    /// can't come back leaves the take listed as missing, never a
    /// recording no one sees.
    @Test func undoListsTheTakeBeforeItsRecordingComesBack() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let kept = try Self.keepTake(in: journal)
        let (take, deletion, recording) = (kept.take, kept.deletion, kept.recording)
        let deleted = try deletion.trash(
            take, by: recording.moveToTrash, puttingBackBy: recording.putBack)

        // Act
        let undone = try deletion.putBack(deleted, of: harborRoad, by: recording.putBack)

        // Assert: put back while listed
        #expect(undone == .putBack)
        #expect(recording.listedAtEachMove == [true, true])
        #expect(recording.isInSong)
        #expect(try recording.listed())
    }

    /// The Trash emptied since the delete: nothing comes back, so the
    /// take isn't listed again as missing, to be looked for.
    @Test func undoAfterTheTrashWasEmptiedListsNothing() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let kept = try Self.keepTake(in: journal)
        let (take, deletion, recording) = (kept.take, kept.deletion, kept.recording)
        let deleted = try deletion.trash(
            take, by: recording.moveToTrash, puttingBackBy: recording.putBack)
        recording.isInTrash = false

        // Act
        let undone = try deletion.putBack(deleted, of: harborRoad, by: recording.putBack)

        // Assert
        #expect(undone == .recordingDeleted)
        #expect(try !recording.listed())
    }

    /// A take whose recording was gone already goes all the same, and
    /// Undo lists it again, missing as it was.
    @Test func aTakeMissingItsRecordingIsDeletedAndUndone() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let kept = try Self.keepTake(in: journal)
        let (take, deletion, recording) = (kept.take, kept.deletion, kept.recording)

        // Act: delete
        let deleted = try deletion.trash(
            take, by: { nil }, puttingBackBy: recording.putBack)

        // Assert: gone
        #expect(deleted.trashed == nil)
        #expect(try !recording.listed())

        // Act: undo
        let undone = try deletion.putBack(deleted, of: harborRoad, by: recording.putBack)

        // Assert: listed again
        #expect(undone == .putBack)
        #expect(try recording.listed())
    }

    /// On a drive with no Trash the recording is deleted for good, then
    /// its row.
    @Test func aTakeDeletedForGoodLosesItsRecordingBeforeItsRow() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let kept = try Self.keepTake(in: journal)
        let (take, deletion, recording) = (kept.take, kept.deletion, kept.recording)

        // Act
        try deletion.delete(take, by: recording.delete)

        // Assert
        #expect(recording.listedAtEachMove == [true])
        #expect(!recording.isInSong)
        #expect(try !recording.listed())
    }

    /// A recording that can't be deleted for good, as its song's folder
    /// went with its drive, keeps its take listed, and says why.
    @Test func aRecordingThatCantBeDeletedForGoodKeepsItsTakeListed() throws {
        // Arrange
        struct FolderGone: Error {}
        let journal = try Journal.inMemory()
        let kept = try Self.keepTake(in: journal)
        let (take, deletion, recording) = (kept.take, kept.deletion, kept.recording)

        // Act & Assert
        #expect(throws: FolderGone.self) {
            try deletion.delete(take) { throw FolderGone() }
        }
        #expect(try recording.listed())
    }
}
