import Foundation
import Journal
import Library

/// One file that holds what a person has made with their library: each
/// song's info, practice setup, sections and chords, and the whole journal.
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

    /// What a restore added.
    public struct Summary: Equatable, Sendable {
        /// Song files written because they were missing.
        public let songFiles: Int
        /// Journal records added because they were missing.
        public let records: Int
    }

    /// This format's version; raised when a field changes meaning.
    public static let currentVersion = 1
    /// The song files a backup carries.
    public static let songFileNames = [
        "info.json", "practice.json", "sections.json", "chords.json",
    ]
    /// The file extension, so the Finder and the app know the file.
    public static let fileExtension = "practicekitbackup"

    /// The format's version.
    public var version = currentVersion
    /// When it was made.
    public let createdAt: Date
    /// The songs' small files.
    public let songs: [SongFiles]
    /// The journal.
    public let journal: JournalArchive

    /// A backup of the songs in `library` and of `journal`.
    @MainActor
    public init(library: LibraryLocation, journal: Journal, at date: Date = .now) throws {
        createdAt = date
        songs = try LibraryScanner.songs(in: library).compactMap { song in
            let files = Self.songFileNames.reduce(into: [String: String]()) { files, name in
                if let text = try? String(
                    contentsOf: song.folder.appending(path: name), encoding: .utf8)
                {
                    files[name] = text
                }
            }
            return files.isEmpty ? nil : SongFiles(relativePath: song.relativePath, files: files)
        }
        self.journal = try journal.archive()
    }

    /// Writes the backup to `url` as JSON, replacing the file atomically.
    public func write(to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(self).write(to: url, options: .atomic)
    }

    /// The backup in the file at `url`.
    public static func read(from url: URL) throws -> LibraryBackup {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(LibraryBackup.self, from: Data(contentsOf: url))
    }

    /// Puts the backup back: song files that are missing from `library` are
    /// written (files already there are kept, being newer), and journal
    /// records that are missing are added. Restoring twice changes nothing.
    @MainActor
    public func restore(into library: LibraryLocation, journal: Journal) throws -> Summary {
        guard version <= Self.currentVersion else {
            throw Journal.RestoreFailure.newerVersion(version)
        }
        var written = 0
        for song in songs {
            let folder = library.folder.appending(
                path: song.relativePath, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for (name, text) in song.files where Self.songFileNames.contains(name) {
                let file = folder.appending(path: name)
                guard !FileManager.default.fileExists(atPath: file.path(percentEncoded: false))
                else { continue }
                try text.write(to: file, atomically: true, encoding: .utf8)
                written += 1
            }
        }
        return Summary(songFiles: written, records: try journal.restore(self.journal))
    }
}
