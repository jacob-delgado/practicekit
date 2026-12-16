import Audio
import Foundation
import Library
import Pipeline
import Testing

@MainActor
struct SongExporterTests {
    private static let artwork = Data([0xFF, 0xD8, 0xFF, 0xE0, 9, 9, 9, 9])

    /// A song imported from a tagged file, as the library holds it.
    private static func importedSong(in workspace: Workspace) async throws -> Song {
        let file = try await workspace.writeTaggedSong(
            named: "Morning.m4a", title: "Morning Tone", artist: "The Sines", artwork: artwork)
        _ = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        )
        .importSong(from: file)
        return try #require(try workspace.listed().first)
    }

    /// An export's progress that does `change` once its first mix is
    /// made, as something else changes the song.
    private static func onFirstMix(
        _ change: @escaping @Sendable () throws -> Void
    ) -> @Sendable (Int, Int) -> Void {
        { done, _ in
            guard done == 1 else { return }
            do {
                try change()
            } catch {
                Issue.record(error)
            }
        }
    }

    private static func options(_ format: AudioFileFormat = .aac) -> SongExporter.Options {
        var options = SongExporter.Options()
        options.format = format
        options.slowerSpeeds = []
        return options
    }

    /// Separating a song again puts the mixes made from its old tracks in
    /// the Trash, so an export makes every one again without "Replace
    /// mixes already made", never keeping a mix unlike the song.
    @Test func aSongSeparatedAgainHasEveryMixToMakeAgain() async throws {
        // Arrange: every mix made from the song's first tracks
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Harbor Road.wav")
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            trashItem: workspace.trash.trash)
        _ = try await importer.importSong(from: source)
        let song = try #require(try workspace.listed().first)
        let options = Self.options()
        _ = try await SongExporter(options: options, trashItem: workspace.trash.trash)
            .export(song)
        try #require(try options.pending(for: song).isEmpty)

        // Act: separated again
        _ = try await importer.importSong(from: source)

        // Assert
        #expect(try options.pending(for: song).count == MixRecipe.all.count)
    }

    @Test func everyMixIsMadeTaggedWithTheSongsTitleAlbumAndArtwork() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await Self.importedSong(in: workspace)

        // Act
        let files = try await SongExporter(
            options: Self.options(), trashItem: workspace.trash.trash
        ).export(song).files

        // Assert
        #expect(files.count == MixRecipe.all.count)
        let guitar = try #require(
            files.first { $0.lastPathComponent.hasPrefix("Morning Tone - guitar only") })
        let tags = await SongTags.read(from: guitar)
        #expect(tags.title?.hasPrefix("Morning Tone [guitar only]") == true)
        #expect(tags.album == "Practice (Practice Tracks)")
        #expect(tags.artist == "The Sines")
        #expect(tags.artwork == Self.artwork)
    }

    @Test func mixesAsMP3CarryTheSameTagsAsAnM4A() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await Self.importedSong(in: workspace)

        // Act
        let files = try await SongExporter(
            options: Self.options(.mp3), trashItem: workspace.trash.trash
        ).export(song).files

        // Assert
        #expect(files.count == MixRecipe.all.count)
        #expect(files.allSatisfy { $0.pathExtension == "mp3" })
        let guitar = try #require(
            files.first { $0.lastPathComponent.hasPrefix("Morning Tone - guitar only") })
        let tags = await SongTags.read(from: guitar)
        #expect(tags.title?.hasPrefix("Morning Tone [guitar only]") == true)
        #expect(tags.album == "Practice (Practice Tracks)")
        #expect(tags.artist == "The Sines")
        #expect(tags.artwork == Self.artwork)
    }

    @Test func exportingAgainMakesNothingNew() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await Self.importedSong(in: workspace)
        let options = Self.options(.flac)
        let exporter = SongExporter(options: options, trashItem: workspace.trash.trash)
        _ = try await exporter.export(song)

        // Act
        let again = try await exporter.export(song)

        // Assert
        #expect(again.files.isEmpty)
        #expect(try options.pending(for: song).isEmpty)
    }

    @Test func aFileMadeAtAnotherTempoIsReplacedNotKeptBeside() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await Self.importedSong(in: workspace)
        let mixes = song.folder.appending(path: "mixes")
        try FileManager.default.createDirectory(at: mixes, withIntermediateDirectories: true)
        let stale = mixes.appending(path: "Morning - drums only - 1 BPM.wav")
        try Data().write(to: stale)
        var options = Self.options(.wav)
        options.replacesExisting = true

        // Act
        _ = try await SongExporter(options: options, trashItem: workspace.trash.trash)
            .export(song)

        // Assert: the stale one gone, made under the song's title before
        // it was renamed
        #expect(!FileManager.default.fileExists(atPath: stale.path(percentEncoded: false)))
        let names = try FileManager.default.contentsOfDirectory(
            atPath: mixes.path(percentEncoded: false))
        let drums = names.filter { $0.contains(" - drums only") }
        #expect(drums.count == 1)
        #expect(drums.allSatisfy { $0.hasPrefix("Morning Tone - drums only") })
        #expect(!names.contains { $0.hasPrefix(".") })
    }

    @Test func aSongWithoutStemsCannotBeExported() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await Self.importedSong(in: workspace)
        try FileManager.default.removeItem(at: try #require(song.stems).folder)
        let stemless = try #require(try workspace.listed().first)

        // Act & Assert
        await #expect(throws: SongExporter.Failure.noStems) {
            _ = try await SongExporter(
                options: Self.options(), trashItem: workspace.trash.trash
            ).export(stemless)
        }
    }

    @Test func aMixesFolderThatCantBeReadStopsTheExport() async throws {
        // Arrange: the song's mixes folder can be written but not read
        let workspace = try Workspace()
        let song = try await Self.importedSong(in: workspace)
        let mixes = song.folder.appending(path: "mixes").path(percentEncoded: false)
        try FileManager.default.createDirectory(atPath: mixes, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o333], ofItemAtPath: mixes)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: mixes)
            workspace.remove()
        }

        // Act & Assert: not every mix made again beside the ones there, and
        // said as the folder, not the song, being at fault
        await #expect(throws: SongExporter.Failure.mixesNotRead) {
            try await SongExporter(
                options: Self.options(.flac), trashItem: workspace.trash.trash
            ).export(song)
        }
    }

    @Test func stoppingReturnsTheFilesAlreadyMadeAndLeavesNoOthers() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await Self.importedSong(in: workspace)
        let exporter = SongExporter(options: Self.options(), trashItem: workspace.trash.trash)

        // Act: stopped once the first file is made
        let files = try await Task {
            try await exporter.export(song) { done, _ in
                if done == 1 { withUnsafeCurrentTask { $0?.cancel() } }
            }.files
        }.value

        // Assert: what it returns is all it left, no working file, and not
        // every mix
        let mixes = song.folder.appending(path: "mixes")
        let left = try FileManager.default.contentsOfDirectory(atPath: mixes.path)
        #expect(!files.isEmpty)
        #expect(files.count < MixRecipe.all.count)
        #expect(Set(files.map(\.lastPathComponent)) == Set(left))
    }

    /// A song moved to the Trash as it exports is said to be gone, never
    /// to be imported again, and none of its mixes kept.
    @Test func aSongMovedToTheTrashAsItExportsIsSaidToBeGone() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await Self.importedSong(in: workspace)
        let trash = FakeTrash(in: workspace)

        // Act
        let thrown = await #expect(throws: SongExporter.Interrupted.self) {
            try await SongExporter(options: Self.options(), trashItem: trash.trash).export(
                song, progress: Self.onFirstMix { _ = try trash.trash(song.folder) })
        }

        // Assert
        #expect(thrown.map { ExportFailure($0) } == .songGone)
        #expect(thrown?.done == 1)
        #expect(thrown?.kept == 0)
    }

    /// A song separated again as it exports has the mixes made from its
    /// earlier tracks put aside in the Trash, never kept as its own.
    @Test func mixesMadeFromTracksSeparatedAgainArePutAside() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await Self.importedSong(in: workspace)
        let trash = FakeTrash(in: workspace)
        let stems = try #require(song.stems).folder
        let earlier = workspace.url.appending(path: "Earlier stems", directoryHint: .isDirectory)
        let exporter = SongExporter(options: Self.options(), trashItem: trash.trash)

        // Act: new tracks moved in once the first mix is made, as
        // Separate Again moves them, the mixes folder left
        let thrown = await #expect(throws: SongExporter.Interrupted.self) {
            try await exporter.export(
                song,
                progress: Self.onFirstMix {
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
        #expect(thrown.map { ExportFailure($0) } == .songChanged)
        #expect(thrown?.kept == 0)
        #expect(mixes.isEmpty)
        #expect(putAside.count == thrown?.done)
    }

    /// On a disk without a Trash, the mixes made from a song's earlier
    /// tracks stay aside beside its mixes, where Export never counts them.
    @Test func mixesMadeFromTracksSeparatedAgainStayAsideWithoutATrash() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await Self.importedSong(in: workspace)
        let stems = try #require(song.stems).folder
        let earlier = workspace.url.appending(path: "Earlier stems", directoryHint: .isDirectory)
        let exporter = SongExporter(
            options: Self.options(), trashItem: { _ in throw CocoaError(.featureUnsupported) })

        // Act
        let thrown = await #expect(throws: SongExporter.Interrupted.self) {
            try await exporter.export(
                song,
                progress: Self.onFirstMix {
                    try FileManager.default.moveItem(at: stems, to: earlier)
                    try FileManager.default.copyItem(at: earlier, to: stems)
                })
        }

        // Assert: nothing left among the mixes; each made beside them
        let mixes = try FileManager.default.contentsOfDirectory(
            atPath: SongFolder.mixes(in: song.folder).path(percentEncoded: false))
        let putAside = try FileManager.default.contentsOfDirectory(
            atPath: song.folder.appending(path: "Earlier mixes").path(percentEncoded: false))
        #expect(mixes.isEmpty)
        #expect(putAside.count == thrown?.done)
    }

    /// A song that fails partway, its mixes folder locked after the first
    /// mix, says how far it got: the mix made is kept.
    @Test func aSongThatFailsPartwaySaysHowManyMixesItMade() async throws {
        // Arrange
        let workspace = try Workspace()
        let song = try await Self.importedSong(in: workspace)
        let mixes = song.folder.appending(path: "mixes").path(percentEncoded: false)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: mixes)
            workspace.remove()
        }

        // Act
        let thrown = await #expect(throws: SongExporter.Interrupted.self) {
            try await SongExporter(
                options: Self.options(.flac), trashItem: workspace.trash.trash
            ).export(
                song,
                progress: Self.onFirstMix {
                    try FileManager.default.setAttributes(
                        [.posixPermissions: 0o555], ofItemAtPath: mixes)
                })
        }

        // Assert
        #expect(thrown.map { ExportFailure($0) } == .notAllowed)
        #expect(thrown?.done == 1)
        #expect(thrown?.kept == 1)
        #expect(thrown?.total == MixRecipe.all.count)
    }
}
