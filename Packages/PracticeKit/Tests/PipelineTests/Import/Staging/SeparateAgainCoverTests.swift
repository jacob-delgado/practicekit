import Foundation
import Library
import Pipeline
import Testing
import UniformTypeIdentifiers

/// Separate Again's cover art replaces the song's, whatever their formats:
/// the song keeps one cover, the new one, under its own name.
@MainActor
struct SeparateAgainCoverTests {
    /// A song whose saved cover can't be read, as `cover.jpg`, separated
    /// again from a copy whose art is a PNG, partly clear: the PNG is the
    /// song's cover, the unreadable one gone, which the library would list
    /// first.
    @Test func aNewPNGCoverReplacesAnUnreadableJPEGOne() async throws {
        // Arrange: Harbor Road, its cover since damaged, kept as cover.jpg
        let workspace = try Workspace()
        defer { workspace.remove() }
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
        let first = try await workspace.writeTaggedSong(
            named: "Harbor Road.m4a", title: "Harbor Road", artist: "The Tide",
            artwork: try CoverFixture.picture(as: .jpeg))
        let folder = try await importer.importSong(from: first).folder
        let jpeg = folder.appending(path: "cover.jpg")
        try Data("not a picture".utf8).write(to: jpeg)
        let copy = try await workspace.writeTaggedSong(
            named: "Harbor Road (copy).m4a", title: "Harbor Road", artist: "The Tide",
            artwork: try CoverFixture.picture(as: .png, transparent: true))

        // Act
        _ = try await importer.importSong(from: copy)

        // Assert
        let song = try #require(try workspace.listed().first)
        let cover = try #require(song.coverArt?.url)
        #expect(cover.lastPathComponent == "cover.png")
        #expect(CoverFixture.read(try Data(contentsOf: cover)).type == UTType.png.identifier)
        #expect(!FileManager.default.fileExists(atPath: jpeg.path(percentEncoded: false)))
    }
}
