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

    @Test func deletingStemsKeepsTheSongButItCannotPlay() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeStems(in: "Song", fileExtension: "flac")
        try folder.write(#"{"bpm": 90}"#, at: "Song/info.json")
        try folder.write(at: "Song/mixes/Song.m4a")

        // Act
        try SongStorage.deleteStems(of: try Self.song(in: folder))

        // Assert
        let song = try Self.song(in: folder)
        #expect(!song.isPlayable)
        #expect(SongStorage.measure(song).stems == 0)
        #expect(
            FileManager.default.fileExists(
                atPath: song.folder.appending(path: "mixes/Song.m4a").path))
    }

    @Test func aSongWithOnlyStemsStaysListedWhenTheyAreDeleted() throws {
        // Arrange: nothing but stems marks the folder as a song
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeStems(in: "Song", fileExtension: "flac")

        // Act
        try SongStorage.deleteStems(of: try Self.song(in: folder))

        // Assert
        #expect(try Self.song(in: folder).name == "Song")
    }

    @Test func deletingMixesKeepsTheStems() throws {
        // Arrange
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeStems(in: "Song", fileExtension: "flac")
        try folder.write("mix", at: "Song/mixes/Song.m4a")

        // Act
        try SongStorage.deleteMixes(of: try Self.song(in: folder))

        // Assert
        let song = try Self.song(in: folder)
        #expect(song.isPlayable)
        #expect(SongStorage.measure(song).mixes == 0)
    }

    @Test func deletingWhatIsNotThereDoesNothing() throws {
        // Arrange: stems only
        let folder = try TemporaryFolder()
        defer { folder.remove() }
        try folder.writeStems(in: "Song", fileExtension: "flac")
        let song = try Self.song(in: folder)

        // Act & Assert
        try SongStorage.deleteMixes(of: song)
        #expect(try Self.song(in: folder).isPlayable)
    }

    @Test func aMissingFolderTakesNoSpace() {
        // Act
        let bytes = FolderSize.bytes(in: URL(filePath: "/nonexistent/\(UUID().uuidString)"))

        // Assert
        #expect(bytes == 0)
    }
}
