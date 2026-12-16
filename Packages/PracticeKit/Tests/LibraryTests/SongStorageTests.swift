import Foundation
import Library
import PracticeVocabulary
import Testing

struct SongStorageTests {
    private static func song(in folder: TemporaryFolder) throws -> Song {
        try #require(try folder.songs().first)
    }

    @Test func stemsAndMixesAreMeasuredSeparately() throws {
        // Arrange: 40 KB of stems and 10 KB of mixes
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let id = try folder.writeSong(title: "Song", stems: false)
        let path = folder.songPath(id)
        for stem in ["drums", "bass", "other", "vocals"] {
            try folder.write(
                String(repeating: "s", count: 10_000), at: "\(path)/stems-1/\(stem).flac")
        }
        try folder.write(String(repeating: "m", count: 10_000), at: "\(path)/mixes/Song.m4a")
        let song = try Self.song(in: folder)

        // Act
        let storage = SongStorage.measure(song)

        // Assert: allocated space is at least the bytes written
        #expect(storage.stems >= 40_000)
        #expect(storage.mixes >= 10_000 && storage.mixes < storage.stems)
    }

    /// A Trash of the test's own, which keeps what it was handed.
    private struct Trash {
        let folder: TemporaryFolder
        private(set) var trashed: [String] = []

        init() throws { folder = try TemporaryFolder() }

        mutating func take(_ url: URL) throws {
            trashed.append(url.lastPathComponent)
            try FileManager.default.moveItem(
                at: url, to: folder.url.appending(path: url.lastPathComponent))
        }
    }

    @Test func deletingStemsMovesThemToTheTrashAndTheSongCannotPlay() throws {
        // Arrange: tracks made twice, the first set half made
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let id = try folder.writeSong(title: "Song")
        try folder.write(at: "\(folder.songPath(id))/stems-1/drums.flac")
        try folder.write(at: "\(folder.songPath(id))/mixes/Song.m4a")
        let song = try Self.song(in: folder)
        var trash = try Trash()
        defer { trash.folder.remove() }

        // Act
        try SongStorage.trashStems(of: song, ifStill: try FolderIdentity(of: song.folder)) {
            try trash.take($0)
        }

        // Assert: every set in the Trash, the song listed still, its
        // mixes kept
        let after = try Self.song(in: folder)
        #expect(trash.trashed.count == 2)
        #expect(trash.trashed.allSatisfy { $0.hasPrefix("stems-") })
        #expect(after.name == "Song")
        #expect(!after.isPlayable)
        #expect(
            FileManager.default.fileExists(
                atPath: after.folder.appending(path: "mixes/Song.m4a").path))
    }

    @Test func aSongMovedAwayKeepsItsTracks() throws {
        // Arrange: the song chosen from a list, then its folder moved away
        // and another put in its place
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let id = try folder.writeSong(title: "Song")
        let chosen = try Self.song(in: folder)
        let identity = try FolderIdentity(of: chosen.folder)
        let away = try TemporaryFolder()
        defer { away.remove() }
        try FileManager.default.moveItem(at: chosen.folder, to: away.url.appending(path: "Song"))
        try folder.writeSong(id, title: "Song")
        var trash = try Trash()
        defer { trash.folder.remove() }

        // Act & Assert: refused, and the other folder's tracks stay
        #expect(throws: SongStorage.DeletionFailure.songChanged) {
            try SongStorage.trashStems(of: chosen, ifStill: identity) { try trash.take($0) }
        }
        #expect(trash.trashed.isEmpty)
        #expect(try Self.song(in: folder).isPlayable)
    }

    @Test func aSongMovedAwayKeepsItsMixes() throws {
        // Arrange: the song chosen, then another folder put in its place
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let id = try folder.writeSong(title: "Song")
        let chosen = try Self.song(in: folder)
        let identity = try FolderIdentity(of: chosen.folder)
        try FileManager.default.removeItem(at: chosen.folder)
        try folder.writeSong(id, title: "Song")
        try folder.write("mix", at: "\(folder.songPath(id))/mixes/Song.m4a")

        // Act & Assert
        #expect(throws: SongStorage.DeletionFailure.songChanged) {
            try SongStorage.deleteMixes(of: chosen, ifStill: identity)
        }
        #expect(SongStorage.measure(try Self.song(in: folder)).mixes > 0)
    }

    @Test func deletingMixesKeepsTheStems() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let id = try folder.writeSong(title: "Song")
        try folder.write("mix", at: "\(folder.songPath(id))/mixes/Song.m4a")
        let song = try Self.song(in: folder)

        // Act
        try SongStorage.deleteMixes(of: song, ifStill: try FolderIdentity(of: song.folder))

        // Assert
        let after = try Self.song(in: folder)
        #expect(after.isPlayable)
        #expect(SongStorage.measure(after).mixes == 0)
    }

    @Test func deletingWhatIsNotThereDoesNothing() throws {
        // Arrange: stems only
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeSong(title: "Song")
        let song = try Self.song(in: folder)

        // Act & Assert
        try SongStorage.deleteMixes(of: song, ifStill: try FolderIdentity(of: song.folder))
        #expect(try Self.song(in: folder).isPlayable)
    }

    @Test func removingASongMovesItsWholeFolderToTheTrash() throws {
        // Arrange: a song beside another
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeSong(title: "Song")
        try folder.writeSong(title: "Other")
        let library = LibraryLocation(folder: folder.url)
        let song = try #require(try folder.songs().first { $0.name == "Song" })
        var trashed: [URL] = []

        // Act
        try SongStorage.moveToTrash(song, in: library) { url in
            trashed.append(url)
            try FileManager.default.moveItem(at: url, to: folder.url.appending(path: ".Trash"))
        }

        // Assert: the song's folder, all of it, and nothing else
        #expect(trashed.map(\.lastPathComponent) == [song.folder.lastPathComponent])
        #expect(try folder.songs().map(\.name) == ["Other"])
    }

    @Test func aSongIsMovedToTheTrashByItsOwnFolderAlone() throws {
        // Arrange: a song whose folder is said to be the library's
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        let library = LibraryLocation(folder: folder.url)
        let id = SongID()
        let song = Song(
            id: id, folder: folder.url, stems: nil,
            facts: SongFacts(
                title: "Song", artist: nil, album: nil, recordingSeconds: 180,
                recordingTuningSemitones: nil, stemsID: UUID()))
        var trashed: [URL] = []

        // Act
        try SongStorage.moveToTrash(song, in: library) { trashed.append($0) }

        // Assert: its own folder in Songs, never the library
        #expect(trashed == [SongFolder.folder(of: id, in: library)])
    }

    @Test func aMissingFolderTakesNoSpace() {
        // Act
        let bytes = FolderSize.bytes(in: URL(filePath: "/nonexistent/\(UUID().uuidString)"))

        // Assert
        #expect(bytes == 0)
    }
}
