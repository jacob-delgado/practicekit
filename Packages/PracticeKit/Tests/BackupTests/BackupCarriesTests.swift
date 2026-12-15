import Backup
import Foundation
import Journal
import Library
import Reports
import Testing

/// What a backup carries beyond the song files it began with: the
/// person's own work on a song, and every reply file as it is, a file
/// that can't be read left out and said, never failing the backup.
@MainActor
struct BackupCarriesTests {
    private static func folder() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "BackupTests-\(UUID().uuidString)")
    }

    private static func write(_ text: String, _ path: String, in root: URL) throws {
        let file = root.appending(path: path)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
    }

    /// A corrected chord lane, a song's tuning and capo, and lyrics the
    /// person removed are their own work, which no import makes again.
    @Test func aBackupCarriesTheChordLaneTuningAndRemovedLyrics() throws {
        // Arrange
        let old = Self.folder()
        let new = Self.folder()
        defer {
            try? FileManager.default.removeItem(at: old)
            try? FileManager.default.removeItem(at: new)
        }
        try Self.write(#"{"bpm": 92}"#, "Song/info.json", in: old)
        try Self.write(#"{"isCorrected": true}"#, "Song/chord-timeline.json", in: old)
        try Self.write(#"{"capo": 2}"#, "Song/tuning.json", in: old)
        try Self.write("", "Song/.lyrics-removed", in: old)
        let file = old.appending(path: "backup.\(LibraryBackup.fileExtension)")

        // Act
        try LibraryBackup(library: LibraryLocation(folder: old), journal: try Journal(url: nil))
            .write(to: file)
        let summary = try LibraryBackup.read(from: file).restore(
            into: LibraryLocation(folder: new), journal: try Journal(url: nil))

        // Assert: the info, and the three
        #expect(summary.songFiles == 4)
        #expect(
            try String(contentsOf: new.appending(path: "Song/chord-timeline.json"), encoding: .utf8)
                == #"{"isCorrected": true}"#)
        #expect(
            try String(contentsOf: new.appending(path: "Song/tuning.json"), encoding: .utf8)
                == #"{"capo": 2}"#)
        #expect(
            FileManager.default.fileExists(
                atPath: new.appending(path: "Song/.lyrics-removed").path(percentEncoded: false)))
    }

    /// What the save panel says a backup carries comes from the files it
    /// carries, so the two never disagree.
    @Test func whatEachSongCarriesIsSaidForEveryFileCarried() {
        // Act
        let said = LibraryBackup.whatEachSongCarries

        // Assert
        #expect(
            said == [
                "info", "practice setup", "sections", "chords", "chord lane", "key", "lyrics",
                "tab", "tuning", "capo",
            ])
    }

    /// A reply set aside as damaged may not be text at all: a backup
    /// carries its bytes as they are.
    @Test func aReplyThatIsntTextIsCarriedAsItIs() throws {
        // Arrange: a damaged reply cut inside "José"
        let old = Self.folder()
        let new = Self.folder()
        defer {
            try? FileManager.default.removeItem(at: old)
            try? FileManager.default.removeItem(at: new)
        }
        let name = "\(UUID().uuidString).damaged.json"
        let damaged = Data(#"{"written":"Jos"#.utf8) + Data([0xC3])
        let replies = ReplyDrafts(inLibrary: old).folder
        try FileManager.default.createDirectory(at: replies, withIntermediateDirectories: true)
        try damaged.write(to: replies.appending(path: name))
        let file = old.appending(path: "backup.\(LibraryBackup.fileExtension)")

        // Act
        let backup = try LibraryBackup(
            library: LibraryLocation(folder: old), journal: try Journal(url: nil))
        try backup.write(to: file)
        let summary = try LibraryBackup.read(from: file).restore(
            into: LibraryLocation(folder: new), journal: try Journal(url: nil))

        // Assert
        #expect(backup.unreadReplies.isEmpty)
        #expect(summary.replies == 1)
        #expect(
            try Data(contentsOf: ReplyDrafts(inLibrary: new).folder.appending(path: name))
                == damaged)
    }

    /// A reply that can't be read is left out and said, as a song file
    /// is: the rest is backed up.
    @Test func aReplyThatCantBeReadIsLeftOutAndSaid() throws {
        // Arrange: one reply locked, one readable
        let library = Self.folder()
        defer { try? FileManager.default.removeItem(at: library) }
        let replies = ReplyDrafts(inLibrary: library).folder
        try FileManager.default.createDirectory(at: replies, withIntermediateDirectories: true)
        let locked = "\(UUID().uuidString).json"
        let readable = "\(UUID().uuidString).json"
        try "{}".write(to: replies.appending(path: locked), atomically: true, encoding: .utf8)
        try "{}".write(to: replies.appending(path: readable), atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0],
            ofItemAtPath: replies.appending(path: locked).path(percentEncoded: false))

        // Act
        let backup = try LibraryBackup(
            library: LibraryLocation(folder: library), journal: try Journal(url: nil))

        // Assert
        #expect(backup.unreadReplies == [locked])
        #expect(Array(backup.replies.keys) == [readable])
    }

    /// A backup made before replies were carried as bytes still restores
    /// them: they were carried as text.
    @Test func aBackupWithRepliesAsTextStillRestoresThem() throws {
        // Arrange: a backup whose replies were written as text
        let root = Self.folder()
        let new = Self.folder()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: new)
        }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appending(path: "old.\(LibraryBackup.fileExtension)")
        try LibraryBackup(library: LibraryLocation(folder: root), journal: try Journal(url: nil))
            .write(to: file)
        var json = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        let name = "\(UUID().uuidString).json"
        json["version"] = 2
        json["replyFiles"] = nil
        json["replies"] = [name: #"{"version":1}"#]
        try JSONSerialization.data(withJSONObject: json).write(to: file)

        // Act
        let summary = try LibraryBackup.read(from: file).restore(
            into: LibraryLocation(folder: new), journal: try Journal(url: nil))

        // Assert
        #expect(summary.replies == 1)
        #expect(
            try String(
                contentsOf: ReplyDrafts(inLibrary: new).folder.appending(path: name),
                encoding: .utf8) == #"{"version":1}"#)
    }
}
