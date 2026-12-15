import Backup
import Foundation
import Journal
import Library
import Reports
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
        try Self.write(#"{"chosen": {"home": 7, "mode": "mixolydian"}}"#, "Song/key.json", in: old)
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
        #expect(summary.songFiles == 4)
        #expect(try restored.people().map(\.name) == ["Sam"])
        #expect(
            try String(contentsOf: new.appending(path: "Song/practice.json"), encoding: .utf8)
                == #"{"speed": 0.8}"#)
        #expect(
            FileManager.default.fileExists(
                atPath: new.appending(path: "Song/key.json").path(percentEncoded: false)))
        #expect(
            !FileManager.default.fileExists(
                atPath: new.appending(path: "Song/stems").path(percentEncoded: false)))
    }

    @Test func aSongFileThatCantBeReadIsLeftOutAndTheSongNamed() throws {
        // Arrange: one song's sections can't be read
        let root = Self.folder()
        defer { try? FileManager.default.removeItem(at: root) }
        try Self.write(#"{"bpm": 92}"#, "Song A/info.json", in: root)
        try Self.write("[]", "Song A/sections.json", in: root)
        try Self.write(#"{"bpm": 120}"#, "Song B/info.json", in: root)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0],
            ofItemAtPath: root.appending(path: "Song A/sections.json").path(percentEncoded: false))
        let journal = try Journal(url: nil)

        // Act
        let backup = try LibraryBackup(library: LibraryLocation(folder: root), journal: journal)

        // Assert: the rest is backed up, and the song is named
        #expect(backup.songsWithUnreadFiles == ["Song A"])
        #expect(backup.unopenedFolders.isEmpty)
        #expect(backup.songs.map(\.relativePath).sorted() == ["Song A", "Song B"])
        let songA = backup.songs.first { $0.relativePath == "Song A" }
        #expect(songA?.files.keys.sorted() == ["info.json"])
    }

    @Test func aFolderThatCantBeOpenedIsLeftOutAndNamed() throws {
        // Arrange: a folder of songs that can't be opened
        let root = Self.folder()
        let locked = root.appending(path: "Old").path(percentEncoded: false)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked)
            try? FileManager.default.removeItem(at: root)
        }
        try Self.write(#"{"bpm": 92}"#, "Old/Song A/info.json", in: root)
        try Self.write(#"{"bpm": 120}"#, "Song B/info.json", in: root)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: locked)
        let journal = try Journal(url: nil)

        // Act
        let backup = try LibraryBackup(library: LibraryLocation(folder: root), journal: journal)

        // Assert: the rest is backed up, and the folder is named apart
        // from a song: none of its songs is in the backup
        #expect(backup.unopenedFolders == ["Old"])
        #expect(backup.songsWithUnreadFiles.isEmpty)
        #expect(backup.songs.map(\.relativePath) == ["Song B"])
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

    @Test(arguments: [
        "../outside", "/tmp/elsewhere", "Song/../../outside", "~/Library", "", "Song//x", "./Song",
    ])
    func aSongFolderOutsideTheLibraryRestoresNothing(path: String) throws {
        // Arrange: a backup whose second song was tampered with
        let root = Self.folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let json = """
            {"version": 1, "createdAt": "2026-12-03T12:00:00Z",
             "songs": [{"relativePath": "Fine", "files": {"info.json": "{}"}},
                       {"relativePath": \(String(reflecting: path)), "files": {"info.json": "{}"}}],
             "journal": {"version": 1, "people": [], "sessions": [], "goals": [], "songProgress": [],
                         "playTimes": [], "scales": [], "drills": [], "lessons": [], "help": [],
                         "songRatings": [], "stepTimes": [], "cards": []}}
            """
        let file = root.appending(path: "tampered.practicekitbackup")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try json.write(to: file, atomically: true, encoding: .utf8)
        let journal = try Journal(url: nil)

        // Act & Assert
        #expect(throws: LibraryBackup.RestoreFailure.songOutsideLibrary(path)) {
            try LibraryBackup.read(from: file).restore(
                into: LibraryLocation(folder: root.appending(path: "library")), journal: journal)
        }
        #expect(
            !FileManager.default.fileExists(
                atPath: root.appending(path: "library/Fine").path(percentEncoded: false)))
    }

    @Test func aSymbolicLinkOutOfTheLibraryIsRefused() throws {
        // Arrange: a song folder that is a link to somewhere else
        let root = Self.folder()
        let outside = Self.folder()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: outside)
        }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(
            at: root.appending(path: "Song"), withDestinationURL: outside)

        // Act & Assert
        #expect(throws: LibraryBackup.RestoreFailure.songOutsideLibrary("Song")) {
            _ = try LibraryBackup.folder(for: "Song", in: LibraryLocation(folder: root))
        }
        #expect(
            try LibraryBackup.folder(for: "Albums/Song B", in: LibraryLocation(folder: root))
                .lastPathComponent == "Song B")
    }

    @Test func aBackupCarriesEachPersonsRigs() throws {
        // Arrange
        let root = Self.folder()
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appending(path: "backup.\(LibraryBackup.fileExtension)")
        let rigs = ["rigs-1234": #"[{"name":"Clean"}]"#]

        // Act
        try LibraryBackup(
            library: LibraryLocation(folder: root), journal: try Journal(url: nil), rigs: rigs
        ).write(to: file)
        let read = try LibraryBackup.read(from: file)

        // Assert
        #expect(read.rigs == rigs)
    }

    /// A reply the reviewer sent from this library is kept beside it, so
    /// a report opened again goes on from it: restored, the report reopened
    /// on a new Mac sends each comment once, not twice.
    @Test func aBackupCarriesTheRepliesSent() throws {
        // Arrange: Sam's report, replied to from the old library
        let old = Self.folder()
        let new = Self.folder()
        defer {
            try? FileManager.default.removeItem(at: old)
            try? FileManager.default.removeItem(at: new)
        }
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let report = try PracticeReport.make(
            from: journal, for: sam, in: DateInterval(start: .now - 7 * 86_400, end: .now))
        var sent = ReplyDraft()
        sent[day: Calendar.current.startOfDay(for: .now)] = "Lovely tone"
        try ReplyDrafts(inLibrary: old).keep(sent, for: report)
        let file = old.appending(path: "backup.\(LibraryBackup.fileExtension)")

        // Act
        try LibraryBackup(library: LibraryLocation(folder: old), journal: journal).write(to: file)
        _ = try LibraryBackup.read(from: file).restore(
            into: LibraryLocation(folder: new), journal: try Journal(url: nil))

        // Assert
        #expect(try ReplyDrafts(inLibrary: new).draft(for: report) == sent)
    }

    /// Lyrics a person corrected and the tab they added are their own
    /// work, which no import makes again: a backup carries them, the tab
    /// file as it came, a Guitar Pro file's bytes included.
    @Test func aBackupCarriesASongsLyricsAndTab() throws {
        // Arrange
        let old = Self.folder()
        let new = Self.folder()
        defer {
            try? FileManager.default.removeItem(at: old)
            try? FileManager.default.removeItem(at: new)
        }
        let tab = Data([0x50, 0x4B, 0x03, 0x04, 0x00, 0xFF, 0xFE])
        try Self.write(#"{"bpm": 92}"#, "Song/info.json", in: old)
        try Self.write("[00:12.00]Hello", "Song/lyrics.lrc", in: old)
        try Self.write(#"{"fileName": "tab.gp", "part": 1}"#, "Song/tab.json", in: old)
        try tab.write(to: old.appending(path: "Song/tab.gp"))
        let file = old.appending(path: "backup.\(LibraryBackup.fileExtension)")

        // Act
        try LibraryBackup(library: LibraryLocation(folder: old), journal: try Journal(url: nil))
            .write(to: file)
        let summary = try LibraryBackup.read(from: file).restore(
            into: LibraryLocation(folder: new), journal: try Journal(url: nil))

        // Assert: the info, and the lyrics, the tab's setting and its file
        #expect(summary.songFiles == 4)
        #expect(
            try String(contentsOf: new.appending(path: "Song/lyrics.lrc"), encoding: .utf8)
                == "[00:12.00]Hello")
        #expect(
            try String(contentsOf: new.appending(path: "Song/tab.json"), encoding: .utf8)
                == #"{"fileName": "tab.gp", "part": 1}"#)
        #expect(try Data(contentsOf: new.appending(path: "Song/tab.gp")) == tab)
    }

    /// A property left out of an explicit `CodingKeys` compiles, and is
    /// never written: a backup would lack it without a word. Every field of
    /// a full backup is in its JSON, but what it says as it is made.
    @Test func aFullBackupWritesEveryField() throws {
        // Arrange: a song with its files and a tab, a rig, a reply sent
        let library = Self.folder()
        defer { try? FileManager.default.removeItem(at: library) }
        try Self.write(#"{"bpm": 92}"#, "Song/info.json", in: library)
        try Data([0x50, 0x4B]).write(to: library.appending(path: "Song/tab.gp"))
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let report = try PracticeReport.make(
            from: journal, for: sam, in: DateInterval(start: .now - 7 * 86_400, end: .now))
        var sent = ReplyDraft()
        sent[day: Calendar.current.startOfDay(for: .now)] = "Lovely tone"
        try ReplyDrafts(inLibrary: library).keep(sent, for: report)
        let backup = try LibraryBackup(
            library: LibraryLocation(folder: library), journal: journal,
            rigs: [sam.id.uuidString: "Les Paul"])

        // Act
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(backup))

        // Assert: the journal's own fields are JournalArchiveTests'
        let leftOut = Encoded.fieldsLeftOut(of: backup, from: json).filter {
            !$0.hasPrefix("journal.")
        }
        #expect(leftOut == ["songsWithUnreadFiles", "unopenedFolders", "unreadReplies"])
    }

    @Test func aBackupFromBeforeRigsStillOpens() throws {
        // Arrange: a backup written without the rigs field
        let root = Self.folder()
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appending(path: "old.\(LibraryBackup.fileExtension)")
        let backup = try LibraryBackup(
            library: LibraryLocation(folder: root), journal: try Journal(url: nil))
        try backup.write(to: file)
        var json = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        json["rigs"] = nil
        try JSONSerialization.data(withJSONObject: json).write(to: file)

        // Act
        let read = try LibraryBackup.read(from: file)

        // Assert
        #expect(read.rigs.isEmpty)
    }
}
