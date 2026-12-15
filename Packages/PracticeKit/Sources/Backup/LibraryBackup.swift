import Foundation
import Journal
import Library
import Reports
import Tabs

/// One file that holds what a person has made with their library: each
/// song's own work (``whatEachSongCarries``), the whole journal, each
/// person's rigs, and the replies sent from it. The
/// separated tracks are not in it (they can be separated again from the
/// songs), nor the recordings, too large for it; it is for moving to a new
/// Mac or recovering after a bad update.
public struct LibraryBackup: Codable, Sendable {
    /// One song's small files, by name, as their text, or as they came.
    public struct SongFiles: Codable, Equatable, Sendable {
        /// The song's folder relative to the library.
        public let relativePath: String
        /// Each file's text, by file name.
        public let files: [String: String]
        /// Each file kept as it came, by file name: the tab. Empty in a
        /// backup made before the tab was carried.
        public var data: [String: Data] { savedData ?? [:] }
        private let savedData: [String: Data]?

        init(relativePath: String, files: [String: String], data: [String: Data]) {
            self.relativePath = relativePath
            self.files = files
            savedData = data
        }

        // A property left out of the keys is never written, without a
        // word: LibraryBackupTests' aFullBackupWritesEveryField finds one.
        private enum CodingKeys: String, CodingKey {
            case relativePath, files
            case savedData = "data"
        }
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

    /// Why a backup couldn't be read.
    public enum ReadFailure: Error, Equatable {
        /// It is in iCloud Drive and not downloaded to this Mac yet.
        case notDownloaded
        /// It couldn't be opened: its drive is gone, say. The file may be
        /// fine.
        case notOpened
        /// It was made by a newer PracticeKit, which this one can't read.
        case newerVersion
        /// It isn't a PracticeKit backup at all.
        case notABackup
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

    /// This format's version, raised when an older app would drop or
    /// misread something in it. Version 2 carries the songs' lyrics and
    /// tab, which version 1's app would drop; version 3 the chord lane,
    /// tuning and capo, and lyrics removed, and the replies as bytes
    /// under a key of their own, which version 2's app would drop.
    public static let currentVersion = 3

    /// A song file a backup carries, and what it holds, in a person's
    /// words.
    private struct SongFile {
        let name: String
        let holds: [String]
    }

    /// The song files a backup carries as text: the person's own work,
    /// never what is worked out again from the stems. `key.json` carries
    /// the key the person chose, `chord-timeline.json` the chord lane as
    /// corrected, `lyrics.lrc` the lyrics as corrected and
    /// `.lyrics-removed` that they were removed, and `tab.json` the tab's
    /// part and start.
    private static let songTextFiles = [
        SongFile(name: "info.json", holds: ["info"]),
        SongFile(name: "practice.json", holds: ["practice setup"]),
        SongFile(name: "sections.json", holds: ["sections"]),
        SongFile(name: "chords.json", holds: ["chords"]),
        SongFile(name: "chord-timeline.json", holds: ["chord lane"]),
        SongFile(name: "key.json", holds: ["key"]),
        SongFile(name: "lyrics.lrc", holds: ["lyrics"]),
        SongFile(name: ".lyrics-removed", holds: ["lyrics"]),
        SongFile(name: "tab.json", holds: ["tab"]),
        SongFile(name: "tuning.json", holds: ["tuning", "capo"]),
    ]
    /// The song files a backup carries as text.
    public static let songFileNames = songTextFiles.map(\.name)
    /// The song files a backup carries as they came: the tab file the
    /// person added, in whichever of its formats.
    public static let songDataFileNames = TabFile.extensions.map { "tab.\($0)" }
    /// What a backup carries of each song, in a person's words, each once,
    /// from the files it carries: what the save panel says, so the two
    /// never disagree.
    public static let whatEachSongCarries = songTextFiles.flatMap(\.holds).reduce(into: [String]())
    { words, word in
        if !words.contains(word) { words.append(word) }
    }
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
    /// The replies sent from the library, each as last sent and as
    /// written since, by file name as ``ReplyDrafts`` keeps them, as they
    /// are: a report opened again after a restore goes on from its reply,
    /// so nothing in it is taken in twice. Empty in a backup made before
    /// replies were carried.
    public var replies: [String: Data] { savedReplyFiles ?? [:] }
    private var savedReplyFiles: [String: Data]?
    /// The songs, by folder relative to the library, with a file that
    /// couldn't be read as the backup was made: their other files are in
    /// it. Said when the backup is made; never written into it.
    public private(set) var songsWithUnreadFiles: [String] = []
    /// The folders, relative to the library, that couldn't be opened as
    /// the backup was made, so none of the songs in them is in it. Said
    /// when the backup is made; never written into it.
    public private(set) var unopenedFolders: [String] = []
    /// The reply files that couldn't be read as the backup was made, so
    /// aren't in it (``ReplyDrafts/Carried/unread``). Said when the backup
    /// is made; never written into it.
    public private(set) var unreadReplies: [String] = []

    // A property left out of the keys is never written, without a word:
    // LibraryBackupTests' aFullBackupWritesEveryField finds one.
    private enum CodingKeys: String, CodingKey {
        case version, createdAt, songs, journal
        case savedRigs = "rigs"
        case savedReplyFiles = "replyFiles"
    }

    /// The key a backup before version 3 carried its replies under, as
    /// text.
    private enum TextRepliesKey: String, CodingKey {
        case replies
    }

    /// The backup `decoder` holds; its replies read as text from a backup
    /// made before they were carried as bytes.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decode(Int.self, forKey: .version)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        songs = try container.decode([SongFiles].self, forKey: .songs)
        journal = try container.decode(JournalArchive.self, forKey: .journal)
        savedRigs = try container.decodeIfPresent([String: String].self, forKey: .savedRigs)
        savedReplyFiles = try container.decodeIfPresent(
            [String: Data].self, forKey: .savedReplyFiles)
        if savedReplyFiles == nil {
            let older = try decoder.container(keyedBy: TextRepliesKey.self)
            savedReplyFiles = try older.decodeIfPresent([String: String].self, forKey: .replies)?
                .mapValues { Data($0.utf8) }
        }
    }

    /// A backup of the songs in `library`, of `journal`, and of `rigs`.
    /// On the main actor, as the journal is; the files it reads are each
    /// song's small ones and the replies, and the person waits on it as on
    /// its save panel.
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
            var data: [String: Data] = [:]
            let noteUnread = {
                if unread.last != song.relativePath { unread.append(song.relativePath) }
            }
            for name in Self.songFileNames {
                do {
                    files[name] = try Self.text(of: song.folder.appending(path: name))
                } catch {
                    noteUnread()
                }
            }
            for name in Self.songDataFileNames {
                do {
                    data[name] = try Self.contents(of: song.folder.appending(path: name))
                } catch {
                    noteUnread()
                }
            }
            guard !files.isEmpty || !data.isEmpty else { return nil }
            return SongFiles(relativePath: song.relativePath, files: files, data: data)
        }
        songsWithUnreadFiles = unread
        unopenedFolders = scan.unopenedFolders
        self.journal = try journal.archive()
        let replies = ReplyDrafts(inLibrary: library.folder).allKept()
        savedReplyFiles = replies.files
        unreadReplies = replies.unread
    }

    /// The text of the song file at `url`, or nil when there is none.
    private static func text(of url: URL) throws -> String? {
        do {
            return try String(contentsOf: url, encoding: .utf8)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        }
    }

    /// The contents of the song file at `url`, or nil when there is none.
    private static func contents(of url: URL) throws -> Data? {
        do {
            return try Data(contentsOf: url)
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

    /// The version a backup says it is, alone: read first, so a newer
    /// one whose shape changed is said to be newer, not to be no backup.
    private struct VersionOnly: Decodable {
        let version: Int
    }

    /// The backup in the file at `url`.
    public static func read(from url: URL) throws(ReadFailure) -> LibraryBackup {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw isInICloudNotDownloaded(url) ? .notDownloaded : .notOpened
        }
        do {
            let version = try FileCoding.decoder.decode(VersionOnly.self, from: data).version
            guard version <= currentVersion else { throw ReadFailure.newerVersion }
            return try FileCoding.decoder.decode(LibraryBackup.self, from: data)
        } catch ReadFailure.newerVersion {
            throw .newerVersion
        } catch {
            throw .notABackup
        }
    }

    /// Whether the file at `url` is in iCloud Drive and not on this Mac.
    private static func isInICloudNotDownloaded(_ url: URL) -> Bool {
        do {
            let values = try url.resourceValues(forKeys: [
                .isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey,
            ])
            return values.isUbiquitousItem == true
                && values.ubiquitousItemDownloadingStatus != .current
        } catch {
            // Not even its iCloud state reads: it couldn't be opened.
            return false
        }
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
            let texts = song.files.filter { Self.songFileNames.contains($0.key) }
                .mapValues { Data($0.utf8) }
            let asTheyCame = song.data.filter { Self.songDataFileNames.contains($0.key) }
            for (name, contents) in texts.merging(asTheyCame, uniquingKeysWith: { text, _ in text })
            {
                let file = folder.appending(path: name)
                guard !FileManager.default.fileExists(atPath: file.path(percentEncoded: false))
                else { continue }
                try contents.write(to: file, options: .atomic)
                written += 1
            }
        }
        return written
    }
}
