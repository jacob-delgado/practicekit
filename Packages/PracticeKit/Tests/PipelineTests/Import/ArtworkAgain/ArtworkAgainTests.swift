import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Testing

/// Save Artwork Again: a song whose new tracks are in, but whose artwork
/// wasn't saved with them, has it saved from its file in a moment, never
/// separated again, and never brought back to a library it has left.
@MainActor
struct ArtworkAgainTests {
    @Test func theFilesArtworkBecomesTheSongsCoverAlone() async throws {
        // Arrange: Harbor Road imported, its cover since lost
        let workspace = try Workspace()
        defer { workspace.remove() }
        let separator = FakeSeparator()
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: separator)
        let png = try CoverFixture.picture(as: .png)
        let file = try await workspace.writeTaggedSong(
            named: "Harbor Road.m4a", title: "Harbor Road", artist: "The Tide", artwork: png)
        let saved = try await importer.importSong(from: file)
        let song = try #require(SongID(folderName: saved.folder.lastPathComponent))
        try FileManager.default.removeItem(
            at: saved.folder.appending(path: CoverArt.fileName(for: png)))

        // Act
        try await importer.saveArtworkAgain(from: file, toSong: song)

        // Assert: its cover saved, its tracks the ones it had
        let listed = try #require(try workspace.listed().first)
        #expect(try Data(contentsOf: try #require(listed.coverArt)) == png)
        #expect(listed.stems?.folder.lastPathComponent == saved.stems.folder.lastPathComponent)
        #expect(separator.callCount == 1)
    }

    @Test func aFileNoLongerThereIsSaidMissing() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
        let (file, song) = try await Self.imported(by: importer, in: workspace)
        try FileManager.default.removeItem(at: file)

        // Act & Assert
        await #expect(throws: SongImporter.ArtworkFailure.missing) {
            try await importer.saveArtworkAgain(from: file, toSong: song)
        }
    }

    @Test func aFileWithNoArtworkHasNoneToSave() async throws {
        // Arrange: a WAV, which carries no artwork
        let workspace = try Workspace()
        defer { workspace.remove() }
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
        let file = try workspace.writeSong(named: "Harbor Road.wav")
        let saved = try await importer.importSong(from: file)
        let song = try #require(SongID(folderName: saved.folder.lastPathComponent))

        // Act & Assert
        await #expect(throws: SongImporter.ArtworkFailure.noArtwork) {
            try await importer.saveArtworkAgain(from: file, toSong: song)
        }
    }

    /// A song moved to the Trash since stays there: its folder is never
    /// made again for the library to list.
    @Test func aSongGoneFromTheLibraryStaysGone() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
        let (file, song) = try await Self.imported(by: importer, in: workspace)
        let folder = SongFolder.folder(of: song, in: workspace.library)
        _ = try workspace.trash.trash(folder)

        // Act & Assert
        await #expect(throws: SongImporter.ArtworkFailure.songGone) {
            try await importer.saveArtworkAgain(from: file, toSong: song)
        }
        #expect(!FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)))
    }

    @Test func aCoverThatCantBeWrittenSaysToCheckTheLibrary() async throws {
        // Arrange: a folder where its cover goes
        let workspace = try Workspace()
        defer { workspace.remove() }
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
        let (file, song) = try await Self.imported(by: importer, in: workspace)
        let cover = SongFolder.folder(of: song, in: workspace.library).appending(
            path: CoverArt.fileName(for: try CoverFixture.picture(as: .png)))
        try FileManager.default.removeItem(at: cover)
        try FileManager.default.createDirectory(
            at: cover.appending(path: "in the way"), withIntermediateDirectories: true)

        // Act & Assert
        await #expect(throws: SongImporter.ArtworkFailure.unwritable) {
            try await importer.saveArtworkAgain(from: file, toSong: song)
        }
    }

    /// A song separated again whose artwork wasn't saved with its new
    /// tracks has it saved from its row's file, in a moment, without
    /// separating it once more: it is then in the library whole.
    @Test func saveArtworkAgainSavesTheArtworkWithoutSeparating() async throws {
        // Arrange: Harbor Road separated again as its cover couldn't be
        // written, a folder where it goes, since taken away
        let workspace = try Workspace()
        defer { workspace.remove() }
        let separator = FakeSeparator()
        let runner = try await ImportRunnerTests.runner(in: workspace, separator: separator)
        let png = try CoverFixture.picture(as: .png)
        runner.add([
            try await workspace.writeTaggedSong(
                named: "Harbor Road.m4a", title: "Harbor Road", artist: "The Tide", artwork: png)
        ])
        await runner.start()?.value
        let item = try #require(runner.queue.items.first)
        let song = try #require(workspace.listed().first)
        let cover = song.folder.appending(path: CoverArt.fileName(for: png))
        try FileManager.default.removeItem(at: cover)
        try FileManager.default.createDirectory(
            at: cover.appending(path: "in the way"), withIntermediateDirectories: true)
        try runner.separateAgain(item.id)
        await runner.start()?.value
        try #require(runner.queue.items.first?.status.canSaveArtworkAgain == true)
        try FileManager.default.removeItem(at: cover)

        // Act
        let answer = try await runner.saveArtworkAgain(item.id)

        // Assert
        #expect(answer == .saved(song: "Harbor Road"))
        #expect(
            runner.queue.items.map(\.status.foundLeftOut) == [
                .imported(as: "Harbor Road", found: nil)
            ])
        #expect(try Data(contentsOf: try #require(workspace.listed().first?.coverArt)) == png)
        #expect(separator.callCount == 2)
    }

    /// Harbor Road, with a PNG for its artwork, imported by `importer`
    /// into `workspace`'s library: its file and its song.
    private static func imported(
        by importer: SongImporter, in workspace: Workspace
    ) async throws -> (file: URL, song: SongID) {
        let file = try await workspace.writeTaggedSong(
            named: "Harbor Road.m4a", title: "Harbor Road", artist: "The Tide",
            artwork: try CoverFixture.picture(as: .png))
        let saved = try await importer.importSong(from: file)
        return (file, try #require(SongID(folderName: saved.folder.lastPathComponent)))
    }
}
