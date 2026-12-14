import Foundation
import Journal
import Library
import Reports

/// One file that holds what a person has made with their library: each
/// song's info, practice setup, sections and chords, the whole journal,
/// each person's rigs, and the replies sent from it.
/// The stems are not in it (they can be separated again from the songs); it
/// is for moving to a new Mac or recovering after a bad update.
public struct LibraryBackup: Codable, Sendable {
    /// One song's small files, by name, as their text.
    public struct SongFiles: Codable, Equatable, Sendable {
        /// The song's folder relative to the library.
        public let relativePath: String
        /// Each file's text, by file name.
        public let files: [String: String]
    }

    /// Why a backup was not restored.
    public enum RestoreFailure: Error, Equatable {
        /// A song's folder points outside the library (an absolute path, or
        /// one that climbs out with ".."): the file was not made by
        /// PracticeKit, so nothing in it is restored.
        case songOutsideLibrary(String)
        /// It, or the journal in it, was made by a newer PracticeKit than
        /// this one: nothing in it is restored.
        case newerVersion
        /// Writing into the library or the journal failed: a full disk, a
        /// drive gone. The journal is restored whole or not at all, and
        /// song files and replies written before the failure stay:
        /// restoring again finishes it. The backup is fine.
        case notWritten
    }

    /// What a restore added.
    public struct Summary: Equatable, Sendable {
        /// Song files written because they were missing.
        public let songFiles: Int
        /// Journal records added because they were missing.
        public let records: Int
        /// Reviewers' comments and suggestions removed, as a later reply
        /// in the backup took them back.
        public let takenBack: Int
        /// Replies sent, kept again because they were missing.
        public let replies: Int
    }

    /// This format's version; raised when a field changes meaning.
    public static let currentVersion = 1
    /// The song files a backup carries: the person's own work, never what
    /// is worked out again from the stems. `key.json` carries the key the
    /// person chose.
    public static let songFileNames = [
        "info.json", "practice.json", "sections.json", "chords.json", "key.json",
    ]
    /// The file extension, so the Finder and the app know the file.
    public static let fileExtension = "practicekitbackup"

    /// The name a backup made at `date` is offered under: "PracticeKit
    /// Backup 2026-12-14.practicekitbackup", dated in `timeZone`.
    public static func suggestedName(at date: Date, in timeZone: TimeZone = .current) -> String {
        let day = date.formatted(Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day())
        return "PracticeKit Backup \(day).\(fileExtension)"
    }

    /// The format's version.
    public var version = currentVersion
    /// When it was made.
    public let createdAt: Date
    /// The songs' small files.
    public let songs: [SongFiles]
    /// The journal.
    public let journal: JournalArchive
    /// Each person's rigs as the app saves them (its settings key, then the
    /// rigs' JSON), kept as text so a backup needs no audio code. Empty in a
    /// backup made before rigs were carried.
    public var rigs: [String: String] {
        get { savedRigs ?? [:] }
        set { savedRigs = newValue }
    }
    private var savedRigs: [String: String]?
    /// The replies sent from the library, each as last sent, by file name
    /// as ``ReplyDrafts`` keeps them: a report opened again after a restore
    /// goes on from its reply, so nothing in it is taken in twice. Empty
    /// in a backup made before replies were carried.
    public var replies: [String: String] { savedReplies ?? [:] }
    private var savedReplies: [String: String]?
    /// The songs, by folder relative to the library, with a file that
    /// couldn't be read as the backup was made: their other files are in
    /// it. Said when the backup is made; never written into it.
    public private(set) var songsWithUnreadFiles: [String] = []
    /// The folders, relative to the library, that couldn't be opened as
    /// the backup was made, so none of the songs in them is in it. Said
    /// when the backup is made; never written into it.
    public private(set) var unopenedFolders: [String] = []

    private enum CodingKeys: String, CodingKey {
        case version, createdAt, songs, journal
        case savedRigs = "rigs"
        case savedReplies = "replies"
    }

    /// A backup of the songs in `library`, of `journal`, and of `rigs`.
    @MainActor
    public init(
        library: LibraryLocation, journal: Journal, rigs: [String: String] = [:],
        at date: Date = .now
    ) throws {
        createdAt = date
        savedRigs = rigs
        let scan = try LibraryScanner.scan(in: library)
        var unread: [String] = []
        songs = scan.songs.compactMap { song in
            var files: [String: String] = [:]
            for name in Self.songFileNames {
                do {
                    files[name] = try Self.text(of: song.folder.appending(path: name))
                } catch {
                    if unread.last != song.relativePath { unread.append(song.relativePath) }
                }
            }
            return files.isEmpty ? nil : SongFiles(relativePath: song.relativePath, files: files)
        }
        songsWithUnreadFiles = unread
        unopenedFolders = scan.unopenedFolders
        self.journal = try journal.archive()
        savedReplies = try ReplyDrafts(inLibrary: library.folder).allKept()
    }

    /// The text of the song file at `url`, or nil when there is none.
    private static func text(of url: URL) throws -> String? {
        do {
            return try String(contentsOf: url, encoding: .utf8)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        }
    }

    /// Writes the backup to `url` as JSON, replacing the file atomically.
    public func write(to url: URL) throws {
        try FileCoding.encoder.encode(self).write(to: url, options: .atomic)
    }

    /// The folder for a song at `relativePath`, which must stay inside the
    /// library: no absolute path, no "." or ".." parts, and once resolved
    /// (symbolic links included) still under the library folder.
    public static func folder(
        for relativePath: String, in library: LibraryLocation
    )
        throws(RestoreFailure) -> URL
    {
        let parts = relativePath.split(separator: "/", omittingEmptySubsequences: false)
        guard !relativePath.isEmpty, !relativePath.hasPrefix("/"), !relativePath.hasPrefix("~"),
            !parts.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." })
        else { throw .songOutsideLibrary(relativePath) }
        let root = library.folder.standardizedFileURL.resolvingSymlinksInPath()
        let folder = root.appending(path: relativePath, directoryHint: .isDirectory)
            .standardizedFileURL.resolvingSymlinksInPath()
        guard folder.pathComponents.starts(with: root.pathComponents),
            folder.pathComponents.count > root.pathComponents.count
        else { throw .songOutsideLibrary(relativePath) }
        return folder
    }

    /// The backup in the file at `url`.
    public static func read(from url: URL) throws -> LibraryBackup {
        return try FileCoding.decoder.decode(LibraryBackup.self, from: Data(contentsOf: url))
    }

    /// Puts the backup back: journal records that are missing are added,
    /// then song files and replies sent that are missing from `library`
    /// are written (files already there are kept, being newer).
    /// Restoring twice changes nothing. A backup a newer PracticeKit made,
    /// or one with a song outside the library, is refused before anything
    /// is written.
    @MainActor
    public func restore(
        into library: LibraryLocation, journal: Journal
    ) throws(RestoreFailure)
        -> Summary
    {
        guard version <= Self.currentVersion,
            self.journal.version <= JournalArchive.currentVersion
        else { throw .newerVersion }
        // Every song's folder is checked before anything is written, so a
        // tampered file restores nothing at all.
        let folders = try songs.map { song throws(RestoreFailure) in
            try Self.folder(for: song.relativePath, in: library)
        }
        do {
            let restored = try journal.restore(self.journal)
            let written = try writeSongFiles(into: folders)
            let replies = try ReplyDrafts(inLibrary: library.folder).restore(self.replies)
            return Summary(
                songFiles: written, records: restored.records, takenBack: restored.takenBack,
                replies: replies)
        } catch {
            // Refused above if it could be: what failed is the writing.
            throw .notWritten
        }
    }

    /// Writes each song's files missing from its folder in `folders`, in
    /// the songs' order. Returns how many were written.
    private func writeSongFiles(into folders: [URL]) throws -> Int {
        var written = 0
        for (song, folder) in zip(songs, folders) {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for (name, text) in song.files where Self.songFileNames.contains(name) {
                let file = folder.appending(path: name)
                guard !FileManager.default.fileExists(atPath: file.path(percentEncoded: false))
                else { continue }
                try text.write(to: file, atomically: true, encoding: .utf8)
                written += 1
            }
        }
        return written
    }
}
