import Backup
import Foundation
import Journal
import Library
import Testing

@MainActor
struct LibraryBackupTests {
    private static func folder() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "BackupTests-\(UUID().uuidString)")
    }

    private static func write(_ text: String, _ path: String, in root: URL) throws {
        let file = root.appending(path: path)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
    }

    @Test func aBackupMovesSongsAndTheJournalToANewMac() throws {
        // Arrange: one song with its files and a journal with a person
        let old = Self.folder()
        let new = Self.folder()
        defer {
            try? FileManager.default.removeItem(at: old)
            try? FileManager.default.removeItem(at: new)
        }
        try Self.write(#"{"bpm": 92}"#, "Song/info.json", in: old)
        try Self.write(#"{"speed": 0.8}"#, "Song/practice.json", in: old)
        try Self.write("[]", "Song/sections.json", in: old)
        try Self.write("stems are not backed up", "Song/stems/drums.flac", in: old)
        let journal = try Journal(url: nil)
        _ = try journal.addPerson(named: "Sam", role: .student)
        let file = old.appending(path: "backup.\(LibraryBackup.fileExtension)")

        // Act: back up, then restore on "the new Mac"
        try LibraryBackup(library: LibraryLocation(folder: old), journal: journal).write(to: file)
        let restored = try Journal(url: nil)
        let summary = try LibraryBackup.read(from: file).restore(
            into: LibraryLocation(folder: new), journal: restored)

        // Assert
        #expect(summary.songFiles == 3)
        #expect(try restored.people().map(\.name) == ["Sam"])
        #expect(
            try String(contentsOf: new.appending(path: "Song/practice.json"), encoding: .utf8)
                == #"{"speed": 0.8}"#)
        #expect(
            !FileManager.default.fileExists(
                atPath: new.appending(path: "Song/stems").path(percentEncoded: false)))
    }

    @Test func restoringKeepsNewerFilesAndAddsNothingTwice() throws {
        // Arrange
        let root = Self.folder()
        defer { try? FileManager.default.removeItem(at: root) }
        try Self.write(#"{"bpm": 92}"#, "Song/info.json", in: root)
        let journal = try Journal(url: nil)
        _ = try journal.addPerson(named: "Sam", role: .student)
        let backup = try LibraryBackup(library: LibraryLocation(folder: root), journal: journal)
        try Self.write(#"{"bpm": 95}"#, "Song/info.json", in: root)

        // Act
        let summary = try backup.restore(into: LibraryLocation(folder: root), journal: journal)

        // Assert: the newer file stays, nothing is added
        #expect(summary.songFiles == 0 && summary.records == 0)
        #expect(
            try String(contentsOf: root.appending(path: "Song/info.json"), encoding: .utf8)
                == #"{"bpm": 95}"#)
    }
}
