import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Testing
import UniformTypeIdentifiers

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
        let png = try CoverFixture.picture(as: .png, transparent: true)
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
        let cover = try Data(contentsOf: try #require(listed.coverArt?.url))
        #expect(CoverFixture.read(cover).type == UTType.png.identifier)
        #expect(CoverFixture.read(cover).width == CoverFixture.side)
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

    /// A file that can't be read now isn't said to have no artwork, which
    /// ends the row: it may read once more, as a disk wakes or a copy
    /// finishes, so Save Artwork Again stays to try.
    @Test func aFileThatCantBeReadIsSaidSoToTryAgain() async throws {
        // Arrange: its file since overwritten with what no Mac reads
        let workspace = try Workspace()
        defer { workspace.remove() }
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
        let (file, song) = try await Self.imported(by: importer, in: workspace)
        try Data(repeating: 0x42, count: 4_096).write(to: file)

        // Act & Assert
        await #expect(throws: SongImporter.ArtworkFailure.unreadable) {
            try await importer.saveArtworkAgain(from: file, toSong: song)
        }
        #expect(SongImporter.ArtworkFailure.unreadable.canTryAgain)
    }

    /// A library out of reach, its disk disconnected, is said so, never
    /// that the song left it: once the disk is back, the song is too.
    @Test func aLibraryOutOfReachIsSaidSo() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
        let (file, song) = try await Self.imported(by: importer, in: workspace)
        try FileManager.default.removeItem(at: workspace.library.folder)

        // Act & Assert
        await #expect(throws: SongImporter.ArtworkFailure.libraryGone) {
            try await importer.saveArtworkAgain(from: file, toSong: song)
        }
        #expect(!FileManager.default.fileExists(atPath: workspace.library.folder.path()))
    }

    /// A song moved to the Trash since is said to be there, to be put
    /// back, and stays there: its folder is never made again for the
    /// library to list.
    @Test func aSongInTheTrashIsSaidToBeThere() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
        let (file, song) = try await Self.imported(by: importer, in: workspace)
        let folder = SongFolder.folder(of: song, in: workspace.library)
        _ = try workspace.trash.trash(folder)

        // Act & Assert
        await #expect(throws: SongImporter.ArtworkFailure.songInTheTrash) {
            try await importer.saveArtworkAgain(from: file, toSong: song)
        }
        #expect(!FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)))
    }

    /// A song moved out of the library, or deleted, is said gone, and
    /// stays so.
    @Test func aSongDeletedFromTheLibraryIsSaidGone() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())
        let (file, song) = try await Self.imported(by: importer, in: workspace)
        let folder = SongFolder.folder(of: song, in: workspace.library)
        try FileManager.default.removeItem(at: folder)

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
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let partly = try await PartlyImported(in: workspace)
        try FileManager.default.removeItem(at: partly.cover)

        // Act
        let answer = try await partly.runner.saveArtworkAgain(partly.item.id).value

        // Assert
        #expect(answer == .saved(song: "Harbor Road"))
        #expect(
            partly.runner.queue.items.map(\.status.foundLeftOut) == [
                .imported(as: "Harbor Road", found: nil)
            ])
        let cover = try Data(contentsOf: try #require(workspace.listed().first?.coverArt?.url))
        #expect(CoverFixture.read(cover).type == UTType.png.identifier)
        #expect(CoverFixture.read(cover).width == CoverFixture.side)
        #expect(partly.separator.callCount == 2)
    }

    /// Pressed, the row is saving its artwork at once, before the write
    /// begins, as Separate Again's row is back in line at once: a second
    /// press meanwhile is refused as the button now rules it out.
    @Test func saveArtworkAgainTakesTheRowToSavingAtOnce() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let partly = try await PartlyImported(in: workspace)
        try FileManager.default.removeItem(at: partly.cover)

        // Act
        let saving = try partly.runner.saveArtworkAgain(partly.item.id)

        // Assert
        guard case .savingArtwork = partly.runner.queue.items.first?.status else {
            Issue.record("not saving: \(String(describing: partly.runner.queue.items.first))")
            return
        }
        #expect(throws: ImportQueue.Refusal.wouldNotHelp) {
            try partly.runner.saveArtworkAgain(partly.item.id)
        }
        #expect(await saving.value == .saved(song: "Harbor Road"))
    }

    /// A press that doesn't save the artwork leaves the row partly
    /// imported, saying why, and its button there to try again.
    @Test func artworkStillUnsavedLeavesTheButtonToTryAgain() async throws {
        // Arrange: the row's file gone since
        let workspace = try Workspace()
        defer { workspace.remove() }
        let partly = try await PartlyImported(in: workspace)
        try FileManager.default.removeItem(at: partly.cover)
        try FileManager.default.removeItem(at: partly.item.file)

        // Act
        let answer = try await partly.runner.saveArtworkAgain(partly.item.id).value

        // Assert
        guard case .unsaved(let song, let failure) = answer else {
            Issue.record("said \(answer)")
            return
        }
        #expect(song == "Harbor Road")
        #expect(failure == .missing)
        #expect(partly.runner.queue.items.first?.status.canSaveArtworkAgain == true)
    }

    /// Harbor Road, with a PNG for its artwork, imported by `importer`
    /// into `workspace`'s library: its file and its song.
    private static func imported(
        by importer: SongImporter, in workspace: Workspace
    ) async throws -> (file: URL, song: SongID) {
        let file = try await workspace.writeTaggedSong(
            named: "Harbor Road.m4a", title: "Harbor Road", artist: "The Tide",
            artwork: try CoverFixture.picture(as: .png, transparent: true))
        let saved = try await importer.importSong(from: file)
        return (file, try #require(SongID(folderName: saved.folder.lastPathComponent)))
    }
}

/// Harbor Road, imported by a runner, then separated again as its cover
/// couldn't be written, a folder in the way where the cover goes.
@MainActor
struct PartlyImported {
    let runner: ImportRunner
    /// The song's row, partly imported for its artwork.
    let item: ImportQueue.Item
    /// Where the song's cover goes, a folder in the way.
    let cover: URL
    /// The artwork in the song's file.
    let png: Data
    let separator: FakeSeparator

    init(in workspace: Workspace) async throws {
        separator = FakeSeparator()
        runner = try await ImportRunnerTests.runner(in: workspace, separator: separator)
        png = try CoverFixture.picture(as: .png, transparent: true)
        runner.add([
            try await workspace.writeTaggedSong(
                named: "Harbor Road.m4a", title: "Harbor Road", artist: "The Tide", artwork: png)
        ])
        await runner.start()?.value
        item = try #require(runner.queue.items.first)
        let song = try #require(workspace.listed().first)
        cover = song.folder.appending(path: CoverArt.fileName(for: png))
        try FileManager.default.removeItem(at: cover)
        try FileManager.default.createDirectory(
            at: cover.appending(path: "in the way"), withIntermediateDirectories: true)
        try runner.separateAgain(item.id)
        await runner.start()?.value
        try #require(runner.queue.items.first?.status.canSaveArtworkAgain == true)
    }
}
