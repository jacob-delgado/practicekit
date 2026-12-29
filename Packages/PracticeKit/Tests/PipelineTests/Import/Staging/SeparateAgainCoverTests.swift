import Foundation
import Library
import Pipeline
import Testing

/// Separate Again's cover art replaces the song's, whatever their formats:
/// the song keeps one cover, the new one, under its own name.
@MainActor
struct SeparateAgainCoverTests {
    /// A song whose saved cover can't be read, as `cover.jpg`, separated
    /// again from a copy whose art is a PNG: the PNG is the song's cover,
    /// the unreadable one gone, which the library would list first.
    @Test func aNewPNGCoverReplacesAnUnreadableJPEGOne() async throws {
        // Arrange: Harbor Road, its cover not a picture, saved as cover.jpg
        let workspace = try Workspace()
        defer { workspace.remove() }
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
        let broken = try await workspace.writeTaggedSong(
            named: "Harbor Road.m4a", title: "Harbor Road", artist: "The Tide",
            artwork: Data("not a picture".utf8))
        let folder = try await importer.importSong(from: broken).folder
        try #require(
            FileManager.default.fileExists(
                atPath: folder.appending(path: "cover.jpg").path(percentEncoded: false)))
        let png = try CoverFixture.picture(as: .png)
        let copy = try await workspace.writeTaggedSong(
            named: "Harbor Road (copy).m4a", title: "Harbor Road", artist: "The Tide",
            artwork: png)

        // Act
        _ = try await importer.importSong(from: copy)

        // Assert
        let song = try #require(try workspace.listed().first)
        let cover = try #require(song.coverArt?.url)
        #expect(cover.lastPathComponent == "cover.png")
        #expect(try Data(contentsOf: cover) == png)
        #expect(
            !FileManager.default.fileExists(
                atPath: folder.appending(path: "cover.jpg").path(percentEncoded: false)))
    }
}
