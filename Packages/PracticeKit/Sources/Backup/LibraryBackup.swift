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

    /// Why a backup was not restored.
    public enum RestoreFailure: Error, Equatable {
        /// A song's folder points outside the library (an absolute path, or
        /// one that climbs out with ".."): the file was not made by
        /// PracticeKit, so nothing in it is restored.
        case songOutsideLibrary(String)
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

    /// The folder for a song at `relativePath`, which must stay inside the
    /// library: no absolute path, no "." or ".." parts, and once resolved
    /// (symbolic links included) still under the library folder.
    public static func folder(for relativePath: String, in library: LibraryLocation) throws -> URL {
        let parts = relativePath.split(separator: "/", omittingEmptySubsequences: false)
        guard !relativePath.isEmpty, !relativePath.hasPrefix("/"), !relativePath.hasPrefix("~"),
            !parts.contains(where: { $0.isEmpty || $0 == "." || $0 == ".." })
        else { throw RestoreFailure.songOutsideLibrary(relativePath) }
        let root = library.folder.standardizedFileURL.resolvingSymlinksInPath()
        let folder = root.appending(path: relativePath, directoryHint: .isDirectory)
            .standardizedFileURL.resolvingSymlinksInPath()
        guard folder.pathComponents.starts(with: root.pathComponents),
            folder.pathComponents.count > root.pathComponents.count
        else { throw RestoreFailure.songOutsideLibrary(relativePath) }
        return folder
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
        // Every song's folder is checked before anything is written, so a
        // tampered file restores nothing at all.
        let folders = try songs.map { try Self.folder(for: $0.relativePath, in: library) }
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
        return Summary(songFiles: written, records: try journal.restore(self.journal))
    }
}
