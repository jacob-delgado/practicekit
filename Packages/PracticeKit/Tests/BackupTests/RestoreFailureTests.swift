import Backup
import Foundation
import Journal
import Library
import Testing

/// A restore is all or nothing: refused before anything is written, or
/// failing to write, it leaves the journal as it was and says which.
@MainActor
struct RestoreFailureTests {
    private struct DiskFull: Error {}

    /// A disk that can fill up: saves fail while it is full.
    private final class Disk {
        var isFull = false
    }

    /// A library with one song's info, and a backup of it and a journal
    /// with Sam, under a folder of their own.
    @MainActor
    private struct BackedUp {
        let root: URL
        let backup: LibraryBackup
        /// An empty library to restore into.
        let elsewhere: LibraryLocation

        /// The backup, its journal's format raised by `journalVersionsAhead`.
        init(journalVersionsAhead: Int = 0) throws {
            root = FileManager.default.temporaryDirectory.appending(
                path: "RestoreFailure-\(UUID().uuidString)", directoryHint: .isDirectory)
            let library = root.appending(path: "library", directoryHint: .isDirectory)
            let song = library.appending(path: "Song", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: song, withIntermediateDirectories: true)
            try #"{"bpm": 92}"#.write(
                to: song.appending(path: "info.json"), atomically: true, encoding: .utf8)
            let journal = try Journal(url: nil)
            try journal.addPerson(named: "Sam", role: .student)
            let made = try LibraryBackup(
                library: LibraryLocation(folder: library), journal: journal)
            let file = root.appending(path: "backup.\(LibraryBackup.fileExtension)")
            try made.write(to: file)
            var json = try #require(
                try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
            var archived = try #require(json["journal"] as? [String: Any])
            archived["version"] = JournalArchive.currentVersion + journalVersionsAhead
            json["journal"] = archived
            try JSONSerialization.data(withJSONObject: json).write(to: file)
            backup = try LibraryBackup.read(from: file)
            elsewhere = LibraryLocation(
                folder: root.appending(path: "elsewhere", directoryHint: .isDirectory))
        }

        /// Whether the song's info was written into `elsewhere`.
        var wroteASongFile: Bool {
            FileManager.default.fileExists(
                atPath: elsewhere.folder.appending(path: "Song/info.json").path(
                    percentEncoded: false))
        }
    }

    @Test func aBackupOfANewerJournalIsRefusedBeforeAnythingIsWritten() throws {
        // Arrange
        let backedUp = try BackedUp(journalVersionsAhead: 1)
        defer { try? FileManager.default.removeItem(at: backedUp.root) }
        let journal = try Journal(url: nil)

        // Act & Assert
        #expect(throws: LibraryBackup.RestoreFailure.newerVersion) {
            try backedUp.backup.restore(into: backedUp.elsewhere, journal: journal)
        }
        #expect(!backedUp.wroteASongFile)
        #expect(try journal.people().isEmpty)
    }

    @Test func aRestoreTheJournalCantSaveSaysSoAndKeepsNothingOfIt() throws {
        // Arrange: a journal whose saves fail, as on a full disk
        let backedUp = try BackedUp()
        defer { try? FileManager.default.removeItem(at: backedUp.root) }
        let disk = Disk()
        let journal = try Journal(url: nil) { context in
            if disk.isFull { throw DiskFull() }
            try context.save()
        }
        disk.isFull = true

        // Act & Assert
        #expect(throws: LibraryBackup.RestoreFailure.notWritten) {
            try backedUp.backup.restore(into: backedUp.elsewhere, journal: journal)
        }
        #expect(try journal.people().isEmpty)
    }

    @Test func aRestoreTheLibraryCantTakeSaysSo() throws {
        // Arrange: a library where a file is in the way of the song's folder
        let backedUp = try BackedUp()
        defer { try? FileManager.default.removeItem(at: backedUp.root) }
        try FileManager.default.createDirectory(
            at: backedUp.elsewhere.folder, withIntermediateDirectories: true)
        try "in the way".write(
            to: backedUp.elsewhere.folder.appending(path: "Song"), atomically: true,
            encoding: .utf8)

        // Act & Assert
        #expect(throws: LibraryBackup.RestoreFailure.notWritten) {
            try backedUp.backup.restore(into: backedUp.elsewhere, journal: Journal(url: nil))
        }
    }

    /// A backup that can't be opened is told apart from a file that isn't
    /// one, so no one deletes their only backup for a drive unplugged.
    @Test func aBackupThatCantBeOpenedIsToldApartFromOneThatIsntABackup() throws {
        // Arrange: a backup gone, as its drive is, and a file of another kind
        let backedUp = try BackedUp()
        defer { try? FileManager.default.removeItem(at: backedUp.root) }
        let gone = backedUp.root.appending(path: "gone.\(LibraryBackup.fileExtension)")
        let other = backedUp.root.appending(path: "notes.\(LibraryBackup.fileExtension)")
        try "Practice notes".write(to: other, atomically: true, encoding: .utf8)

        // Act & Assert
        #expect(throws: LibraryBackup.ReadFailure.notOpened) {
            try LibraryBackup.read(from: gone)
        }
        #expect(throws: LibraryBackup.ReadFailure.notABackup) {
            try LibraryBackup.read(from: other)
        }
    }

    /// A newer format whose shape changed is said to be newer, not to be
    /// no backup at all: its version is read first.
    @Test func aBackupOfANewerShapeIsSaidToBeNewer() throws {
        // Arrange: a newer version whose songs read differently
        let backedUp = try BackedUp()
        defer { try? FileManager.default.removeItem(at: backedUp.root) }
        let file = backedUp.root.appending(path: "newer.\(LibraryBackup.fileExtension)")
        let json: [String: Any] = [
            "version": LibraryBackup.currentVersion + 1, "songs": ["changed": true],
        ]
        try JSONSerialization.data(withJSONObject: json).write(to: file)

        // Act & Assert
        #expect(throws: LibraryBackup.ReadFailure.newerVersion) {
            try LibraryBackup.read(from: file)
        }
    }
}
