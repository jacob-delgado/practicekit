import Audio
import Foundation
import Library
import Pipeline
import Testing

struct SongExporterTests {
    private static let artwork = Data([0xFF, 0xD8, 0xFF, 0xE0, 9, 9, 9, 9])

    /// A song imported from a tagged file, as the library holds it.
    private static func importedSong(in workspace: Workspace) async throws -> Song {
        let file = try await workspace.writeTaggedSong(
            named: "Morning.m4a", title: "Morning Tone", artist: "The Sines", artwork: artwork)
        _ = try await SongImporter(library: workspace.library, separator: FakeSeparator())
            .importSong(from: file)
        return try #require(try LibraryScanner.songs(in: workspace.library).first)
    }

    private static func options(_ format: AudioFileFormat = .aac) -> SongExporter.Options {
        var options = SongExporter.Options()
        options.format = format
        options.slowerSpeeds = []
        return options
    }

    @Test func everyMixIsMadeTaggedWithTheSongsTitleAlbumAndArtwork() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await Self.importedSong(in: workspace)

        // Act
        let files = try await SongExporter(options: Self.options()).export(song)

        // Assert
        #expect(files.count == MixRecipe.all.count)
        let guitar = try #require(
            files.first { $0.lastPathComponent.hasPrefix("Morning - guitar only") })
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
        let files = try await SongExporter(options: Self.options(.mp3)).export(song)

        // Assert
        #expect(files.count == MixRecipe.all.count)
        #expect(files.allSatisfy { $0.pathExtension == "mp3" })
        let guitar = try #require(
            files.first { $0.lastPathComponent.hasPrefix("Morning - guitar only") })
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
        let exporter = SongExporter(options: Self.options(.flac))
        _ = try await exporter.export(song)

        // Act
        let again = try await exporter.export(song)

        // Assert
        #expect(again.isEmpty)
        #expect(try exporter.pending(for: song).isEmpty)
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
        _ = try await SongExporter(options: options).export(song)

        // Assert
        #expect(!FileManager.default.fileExists(atPath: stale.path(percentEncoded: false)))
        let names = try FileManager.default.contentsOfDirectory(
            atPath: mixes.path(percentEncoded: false))
        #expect(names.filter { $0.hasPrefix("Morning - drums only") }.count == 1)
        #expect(!names.contains { $0.hasPrefix(".") })
    }

    @Test func aSongWithoutStemsCannotBeExported() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await Self.importedSong(in: workspace)
        try FileManager.default.removeItem(at: song.folder.appending(path: "stems"))
        let stemless = try #require(try LibraryScanner.songs(in: workspace.library).first)

        // Act & Assert
        await #expect(throws: SongExporter.Failure.noStems) {
            _ = try await SongExporter(options: Self.options()).export(stemless)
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
            try await SongExporter(options: Self.options(.flac)).export(song)
        }
    }

    @Test func stoppingReturnsTheFilesAlreadyMadeAndLeavesNoOthers() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await Self.importedSong(in: workspace)
        let exporter = SongExporter(options: Self.options())

        // Act: stopped once the first file is made
        let files = try await Task {
            try await exporter.export(song) { done, _ in
                if done == 1 { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }.value

        // Assert: what it returns is what it left, and not every mix
        let mixes = song.folder.appending(path: "mixes")
        let left = try FileManager.default.contentsOfDirectory(atPath: mixes.path)
            .filter { !$0.hasPrefix(".") }
        #expect(!files.isEmpty)
        #expect(files.count < MixRecipe.all.count)
        #expect(Set(files.map(\.lastPathComponent)) == Set(left))
    }
}
