import Foundation
import Library
import Pipeline
import Testing
import UniformTypeIdentifiers

@MainActor
struct SongTagsTests {
    private static let artwork = Data([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4])

    @Test func tagsAndArtworkAreReadFromTheFile() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let file = try await workspace.writeTaggedSong(
            named: "Track 01.m4a", title: "Morning Tone", artist: "The Sines", artwork: Self.artwork
        )

        // Act
        let tags = await SongTags.read(from: file)

        // Assert
        #expect(tags.title == "Morning Tone")
        #expect(tags.artist == "The Sines")
        #expect(tags.artwork == Self.artwork)
    }

    @Test func aFileWithoutTagsHasNone() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let file = try workspace.writeSong(named: "Song.wav")

        // Act
        let tags = await SongTags.read(from: file)

        // Assert
        #expect(tags == SongTags())
    }

    @Test func aFilesArtworkIsReadAlone() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let file = try await workspace.writeTaggedSong(
            named: "Track 01.m4a", title: "Morning Tone", artist: "The Sines", artwork: Self.artwork
        )

        // Act
        let artwork = try await SongTags.artwork(of: file)

        // Assert
        #expect(artwork == Self.artwork)
    }

    /// A file read whole that has no picture has none: not an error.
    @Test func aFileReadWithoutArtworkHasNone() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let file = try workspace.writeSong(named: "Song.wav")

        // Act
        let artwork = try await SongTags.artwork(of: file)

        // Assert
        #expect(artwork == nil)
    }

    /// A file that can't be read throws, never said to have no artwork:
    /// a read that fails now may not fail next time.
    @Test func aFileThatCantBeReadThrowsForItsArtwork() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let file = workspace.url.appending(path: "Song.m4a")
        try Data(repeating: 0x42, count: 4_096).write(to: file)

        // Act & Assert
        await #expect(throws: (any Error).self) { try await SongTags.artwork(of: file) }
    }

    /// The file's artwork is kept as the song's cover, made again from
    /// its picture (`SongFileCoverTests`), so it is a picture here.
    @Test func importingKeepsTheSongsArtworkAndTags() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let artwork = try CoverFixture.picture(as: .jpeg)
        let file = try await workspace.writeTaggedSong(
            named: "Track 01.m4a", title: "Morning Tone", artist: "The Sines", artwork: artwork)
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())

        // Act
        _ = try await importer.importSong(from: file)

        // Assert
        let song = try #require(try workspace.listed().first)
        let cover = CoverFixture.read(try Data(contentsOf: try #require(song.coverArt?.url)))
        #expect(cover.type == UTType.jpeg.identifier)
        #expect(cover.width == CoverFixture.side)
        #expect(song.facts.title == "Morning Tone")
        #expect(song.facts.artist == "The Sines")
    }
}
