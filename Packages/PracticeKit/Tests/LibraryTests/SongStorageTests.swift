import Foundation
import Library
import Testing

struct SongStorageTests {
    private static func song(in folder: TemporaryFolder) throws -> Song {
        try #require(try LibraryScanner.songs(in: LibraryLocation(folder: folder.url)).first)
    }

    @Test func stemsAndMixesAreMeasuredSeparately() throws {
        // Arrange: 40 KB of stems and 10 KB of mixes
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        for stem in ["drums", "bass", "other", "vocals"] {
            try folder.write(String(repeating: "s", count: 10_000), at: "Song/stems/\(stem).flac")
        }
        try folder.write(String(repeating: "m", count: 10_000), at: "Song/mixes/Song.m4a")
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
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeStems(in: "Song", fileExtension: "flac")
        try folder.write(#"{"bpm": 90}"#, at: "Song/info.json")
        try folder.write(at: "Song/mixes/Song.m4a")
        let song = try Self.song(in: folder)
        var trash = try Trash()
        defer { trash.folder.remove() }

        // Act
        try SongStorage.trashStems(of: song, ifStill: try FolderIdentity(of: song.folder)) {
            try trash.take($0)
        }

        // Assert: in the Trash, the mixes kept
        let after = try Self.song(in: folder)
        #expect(trash.trashed == ["stems"])
        #expect(!after.isPlayable)
        #expect(
            FileManager.default.fileExists(
                atPath: after.folder.appending(path: "mixes/Song.m4a").path))
    }

    @Test func aSongWithOnlyStemsStaysListedWhenTheyAreDeleted() throws {
        // Arrange: nothing but stems marks the folder as a song
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeStems(in: "Song", fileExtension: "flac")
        let song = try Self.song(in: folder)
        var trash = try Trash()
        defer { trash.folder.remove() }

        // Act
        try SongStorage.trashStems(of: song, ifStill: try FolderIdentity(of: song.folder)) {
            try trash.take($0)
        }

        // Assert
        #expect(try Self.song(in: folder).name == "Song")
    }

    @Test func aSongWhoseNameAnotherTookKeepsItsTracks() throws {
        // Arrange: the song chosen from a list, then moved away, and
        // another made under its name
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeStems(in: "Song", fileExtension: "flac")
        let chosen = try Self.song(in: folder)
        let identity = try FolderIdentity(of: chosen.folder)
        let away = try TemporaryFolder()
        defer { away.remove() }
        try FileManager.default.moveItem(at: chosen.folder, to: away.url.appending(path: "Song"))
        try folder.writeStems(in: "Song", fileExtension: "flac")
        var trash = try Trash()
        defer { trash.folder.remove() }

        // Act & Assert: refused, and the other song's tracks stay
        #expect(throws: SongStorage.DeletionFailure.songChanged) {
            try SongStorage.trashStems(of: chosen, ifStill: identity) { try trash.take($0) }
        }
        #expect(trash.trashed.isEmpty)
        #expect(try Self.song(in: folder).isPlayable)
    }

    @Test func aSongWhoseNameAnotherTookKeepsItsMixes() throws {
        // Arrange: the song chosen, then another made under its name
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeStems(in: "Song", fileExtension: "flac")
        let chosen = try Self.song(in: folder)
        let identity = try FolderIdentity(of: chosen.folder)
        try FileManager.default.removeItem(at: chosen.folder)
        try folder.writeStems(in: "Song", fileExtension: "flac")
        try folder.write("mix", at: "Song/mixes/Song.m4a")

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
        try folder.writeStems(in: "Song", fileExtension: "flac")
        try folder.write("mix", at: "Song/mixes/Song.m4a")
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
        try folder.writeStems(in: "Song", fileExtension: "flac")
        let song = try Self.song(in: folder)

        // Act & Assert
        try SongStorage.deleteMixes(of: song, ifStill: try FolderIdentity(of: song.folder))
        #expect(try Self.song(in: folder).isPlayable)
    }

    @Test func removingASongMovesItsWholeFolderToTheTrash() throws {
        // Arrange: a song in a folder of songs, beside another
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeStems(in: "Album/Song", fileExtension: "flac")
        try folder.write(#"{"bpm": 90}"#, at: "Album/Song/info.json")
        try folder.writeStems(in: "Other", fileExtension: "flac")
        let library = LibraryLocation(folder: folder.url)
        let song = try #require(try LibraryScanner.songs(in: library).first { $0.name == "Song" })
        var trashed: [URL] = []

        // Act
        try SongStorage.moveToTrash(song, in: library) { url in
            trashed.append(url)
            try FileManager.default.moveItem(at: url, to: folder.url.appending(path: ".Trash"))
        }

        // Assert: the song's folder, all of it, and nothing else
        #expect(trashed == [song.folder])
        #expect(try LibraryScanner.songs(in: library).map(\.name) == ["Other"])
    }

    @Test func theLibraryFolderItselfIsNeverMovedToTheTrash() throws {
        // Arrange: stems at the library's top, so the library lists itself
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeStems(in: ".", fileExtension: "flac")
        let library = LibraryLocation(folder: folder.url)
        let song = try #require(try LibraryScanner.songs(in: library).first)
        var trashed: [URL] = []

        // Act & Assert: the library, and the journal in it, stay
        #expect(throws: SongStorage.RemovalFailure.isTheLibrary) {
            try SongStorage.moveToTrash(song, in: library) { trashed.append($0) }
        }
        #expect(trashed.isEmpty)
    }

    @Test func aMissingFolderTakesNoSpace() {
        // Act
        let bytes = FolderSize.bytes(in: URL(filePath: "/nonexistent/\(UUID().uuidString)"))

        // Assert
        #expect(bytes == 0)
    }
}
