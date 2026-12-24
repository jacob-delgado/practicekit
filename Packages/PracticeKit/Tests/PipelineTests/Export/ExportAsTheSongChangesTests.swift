import Audio
import Foundation
import Library
import Pipeline
import Testing

/// A song's export as the song moves to the Trash or is separated again:
/// it is said gone, or the mixes made from its earlier tracks are put
/// aside, never kept as its own.
@MainActor
struct ExportAsTheSongChangesTests {
    /// A song moved to the Trash as it exports is said to be gone, never
    /// to be imported again, and none of its mixes kept.
    @Test func aSongMovedToTheTrashAsItExportsIsSaidToBeGone() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await SongExporterTests.importedSong(in: workspace)
        let trash = FakeTrash(in: workspace)

        // Act
        let thrown = await #expect(throws: SongExporter.Interrupted.self) {
            try await SongExporter(options: SongExporterTests.options(), trashItem: trash.trash)
                .export(
                    song,
                    progress: SongExporterTests.onFirstMix { _ = try trash.trash(song.folder) })
        }

        // Assert
        #expect(thrown.map { ExportFailure($0) } == .songGone)
        #expect(thrown?.done == 1)
        #expect(thrown?.kept.isEmpty == true)
    }

    /// A song separated again as it exports has the mixes made from its
    /// earlier tracks put aside in the Trash, never kept as its own.
    @Test func mixesMadeFromTracksSeparatedAgainArePutAside() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await SongExporterTests.importedSong(in: workspace)
        let trash = FakeTrash(in: workspace)
        let stems = try #require(song.stems).folder
        let earlier = workspace.url.appending(path: "Earlier stems", directoryHint: .isDirectory)
        let exporter = SongExporter(options: SongExporterTests.options(), trashItem: trash.trash)

        // Act: new tracks moved in once the first mix is made, as
        // Separate Again moves them, the mixes folder left
        let thrown = await #expect(throws: SongExporter.Interrupted.self) {
            try await exporter.export(
                song,
                progress: SongExporterTests.onFirstMix {
                    try FileManager.default.moveItem(at: stems, to: earlier)
                    try FileManager.default.copyItem(at: earlier, to: stems)
                })
        }

        // Assert: none left as the song's, each made in the Trash
        let mixes = try FileManager.default.contentsOfDirectory(
            atPath: song.folder.appending(path: "mixes").path(percentEncoded: false))
        let putAside = try FileManager.default.contentsOfDirectory(
            atPath: trash.folder.appending(path: "Earlier mixes of Morning Tone").path(
                percentEncoded: false))
        #expect(thrown.map { ExportFailure($0) } == .songChanged(.inTheTrash))
        #expect(thrown?.kept.isEmpty == true)
        #expect(mixes.isEmpty)
        #expect(putAside.count == thrown?.done)
    }

    /// On a disk without a Trash, the mixes made from a song's earlier
    /// tracks stay aside beside its mixes, where Export never counts them.
    @Test func mixesMadeFromTracksSeparatedAgainStayAsideWithoutATrash() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await SongExporterTests.importedSong(in: workspace)
        let stems = try #require(song.stems).folder
        let earlier = workspace.url.appending(path: "Earlier stems", directoryHint: .isDirectory)
        let exporter = SongExporter(
            options: SongExporterTests.options(),
            trashItem: { _ in throw CocoaError(.featureUnsupported) })

        // Act
        let thrown = await #expect(throws: SongExporter.Interrupted.self) {
            try await exporter.export(
                song,
                progress: SongExporterTests.onFirstMix {
                    try FileManager.default.moveItem(at: stems, to: earlier)
                    try FileManager.default.copyItem(at: earlier, to: stems)
                })
        }

        // Assert: nothing left among the mixes; each made beside them,
        // and said so, never said to be in the Trash
        let mixes = try FileManager.default.contentsOfDirectory(
            atPath: SongFolder.mixes(in: song.folder).path(percentEncoded: false))
        let putAside = try FileManager.default.contentsOfDirectory(
            atPath: song.folder.appending(path: "Earlier mixes").path(percentEncoded: false))
        #expect(mixes.isEmpty)
        #expect(putAside.count == thrown?.done)
        #expect(
            thrown.map { ExportFailure($0).explanation(for: song.name) }
                == "Morning Tone was separated again as it exported, so the mixes made from its "
                + "earlier tracks were set aside in an “Earlier mixes” folder in its folder. "
                + "Export it again to make its mixes from the new tracks.")
    }

    /// A song separated again before its first mix is made makes none
    /// from the earlier tracks, and says it wasn't exported, never that
    /// mixes went to the Trash.
    @Test func aSongSeparatedAgainBeforeItsFirstMixMakesNone() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await SongExporterTests.importedSong(in: workspace)
        let trash = FakeTrash(in: workspace)
        let stems = try #require(song.stems).folder
        let earlier = workspace.url.appending(path: "Earlier stems", directoryHint: .isDirectory)
        let exporter = SongExporter(options: SongExporterTests.options(), trashItem: trash.trash)

        // Act: new tracks moved in as the first mix is about to be made
        let thrown = await #expect(throws: SongExporter.Interrupted.self) {
            try await exporter.export(
                song,
                progress: SongExporterTests.once(made: 0) {
                    try FileManager.default.moveItem(at: stems, to: earlier)
                    try FileManager.default.copyItem(at: earlier, to: stems)
                })
        }

        // Assert
        #expect(thrown?.done == 0)
        #expect(trash.names.isEmpty)
        #expect(
            thrown.map { ExportFailure($0).explanation(for: song.name) }
                == "Morning Tone was separated again as it exported, so it wasn't exported. "
                + "Export it again to make its mixes from the new tracks.")
    }
}
