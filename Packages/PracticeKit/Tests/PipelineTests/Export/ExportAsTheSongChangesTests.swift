import Audio
import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Synchronization
import Testing

/// A song's export as the song moves to the Trash, is separated again,
/// or is given artwork: it is said gone, the mixes made from its earlier
/// tracks are put aside, never kept as its own, or every mix takes the
/// new artwork.
@MainActor
@Suite(.timeLimit(.minutes(5)))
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

    /// Artwork chosen for a song as its export makes its mixes reaches
    /// every one, those made before it was chosen too: the export reads
    /// the song's cover again once its mixes are made.
    @Test func artworkChosenAsASongExportsReachesEveryMix() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await SongExporterTests.importedSong(in: workspace)
        let chosen = try CoverFixture.picture(as: .png, width: 64, height: 64)

        // Act: chosen once the first mix is made
        let made = try await SongExporter(
            options: SongExporterTests.options(), trashItem: workspace.trash.trash
        )
        .export(
            song,
            progress: SongExporterTests.onFirstMix { try CoverArt.save(chosen, in: song.folder) })

        // Assert
        try #require(made.files.count > 1)
        for mix in made.files {
            let cover = try #require(await SongTags.read(from: mix).artwork)
            #expect(CoverFixture.read(cover).width == 64, "\(mix.lastPathComponent)")
        }
        #expect(made.artworkNotPut.isEmpty)
    }

    /// A mix this export made that couldn't be given artwork chosen as it
    /// ran is dated before the artwork, so the next export gives it, as it
    /// gives every mix made before the artwork: made after it, the mix
    /// would be passed over, its old artwork kept for good.
    @Test func aMixMadeThatCantTakeArtworkChosenMeanwhileTakesItNextTime() async throws {
        // Arrange: artwork chosen once the first mix is made; the first
        // two locked once the second, made after the artwork, is; both
        // opened again after the export
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await SongExporterTests.importedSong(in: workspace)
        let chosen = try CoverFixture.picture(as: .png, width: 64, height: 64)
        let mixes = SongFolder.mixes(in: song.folder)
        let options = SongExporterTests.options()
        let choose = SongExporterTests.once(made: 1) { try CoverArt.save(chosen, in: song.folder) }
        let lock = SongExporterTests.once(made: 2) {
            try Self.setPermissions(0, ofEveryFileIn: mixes)
        }
        let first = try await SongExporter(options: options, trashItem: workspace.trash.trash)
            .export(song) { done, total in
                choose(done, total)
                lock(done, total)
            }
        try Self.setPermissions(0o644, ofEveryFileIn: mixes)
        let locked = first.artworkNotPut
        try #require(locked.count == 2)

        // Act
        let again = try await SongExporter(options: options, trashItem: workspace.trash.trash)
            .export(song)

        // Assert: both given it, the one made after the artwork too
        #expect(Set(again.givenArtwork) == Set(locked))
        for mix in locked {
            let cover = try #require(await SongTags.read(from: mix).artwork)
            #expect(CoverFixture.read(cover).width == 64, "\(mix.lastPathComponent)")
        }
    }

    /// Artwork that isn't a picture, saved as a song exports, is said at
    /// the end, as one found as the export began is: its mixes keep the
    /// artwork they were made with, never the new one.
    @Test func artworkThatIsntAPictureSavedAsASongExportsIsSaid() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await SongExporterTests.importedSong(in: workspace)
        let notAPicture = Data("not a picture".utf8)

        // Act: saved over its cover once the first mix is made
        let made = try await SongExporter(
            options: SongExporterTests.options(), trashItem: workspace.trash.trash
        )
        .export(
            song,
            progress: SongExporterTests.onFirstMix {
                try notAPicture.write(
                    to: song.folder.appending(path: CoverArt.fileName(for: notAPicture)))
            })

        // Assert
        #expect(made.coverLeftOut == .notAPicture)
        #expect(made.artworkNotPut.isEmpty)
    }

    /// Sets the POSIX permissions of every file in `folder` to `mode`.
    nonisolated private static func setPermissions(
        _ mode: Int, ofEveryFileIn folder: URL
    ) throws {
        let manager = FileManager.default
        for name in try manager.contentsOfDirectory(atPath: folder.path(percentEncoded: false)) {
            try manager.setAttributes(
                [.posixPermissions: mode],
                ofItemAtPath: folder.appending(path: name).path(percentEncoded: false))
        }
    }

    /// Artwork chosen for a song while an export of many makes an
    /// earlier song's mixes goes on the later song's: each song's cover
    /// is read as the export reaches it, never as the library listed it
    /// when the export began.
    @Test func artworkChosenAsAnEarlierSongExportsGoesOnTheLaterSongsMixes() async throws {
        // Arrange: Night Drive has no artwork as the export begins
        let workspace = try Workspace()
        defer { workspace.remove() }
        let morning = try await SongExporterTests.importedSong(in: workspace)
        _ = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        )
        .importSong(from: try workspace.writeSong(named: "Night Drive.wav"))
        let night = try #require(try workspace.listed().first { $0.name == "Night Drive" })
        try #require(night.coverArt == nil)
        let chosen = try CoverFixture.picture(as: .png, width: 64, height: 64)
        let trash = workspace.trash.trash
        let made = Mutex<[SongID: [URL]]>([:])
        let runner = ExportRunner(library: workspace.library) { song, options, progress in
            let mixes = try await SongExporter(options: options, trashItem: trash)
                .export(song, progress: progress)
            if song.id == morning.id { try CoverArt.save(chosen, in: night.folder) }
            made.withLock { $0[song.id] = mixes.files }
            return mixes
        }
        runner.open()

        // Act
        try await runner.start([morning, night], options: SongExporterTests.options()).value

        // Assert
        let nightMixes = made.withLock { $0[night.id] ?? [] }
        try #require(!nightMixes.isEmpty)
        for mix in nightMixes {
            let cover = try #require(await SongTags.read(from: mix).artwork)
            #expect(CoverFixture.read(cover).width == 64, "\(mix.lastPathComponent)")
        }
    }
}
