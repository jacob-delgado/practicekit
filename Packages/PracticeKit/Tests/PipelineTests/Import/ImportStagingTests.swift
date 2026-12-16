import Foundation
import Library
import Pipeline
import Testing

/// Tracks made again replace a song's own only once whole: the old are
/// moved aside, the new moved in, and a failure between puts the old back.
/// The song's mixes, made from the old tracks, never count as made after.
struct ImportStagingTests {
    @Test func aFailureAsTracksAreReplacedPutsTheOldBack() async throws {
        // Arrange: a song in the library, its tracks marked
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let song = try await SongImporter(library: workspace.library, separator: FakeSeparator())
            .importSong(from: source)
        let mark = try #require(SongFolder.stemsFolders(in: song).first).appending(path: "old")
        try Data().write(to: mark)
        let failing = FileMoves(failing: .only(2))
        let importer = SongImporter(
            library: workspace.library, separator: FakeSeparator(), moveItem: failing.move)

        // Act: separated again, the new tracks fail to move in
        await #expect(throws: CocoaError.self) {
            _ = try await importer.importSong(from: source)
        }

        // Assert: the old tracks, as they were; nothing left over
        #expect(FileManager.default.fileExists(atPath: mark.path(percentEncoded: false)))
        #expect(try LibraryScanner.songs(in: workspace.library).first?.isPlayable == true)
        #expect(workspace.leftovers.isEmpty)
    }

    @Test func separatingAgainPutsTheSongsOldMixesInTheTrash() async throws {
        // Arrange: a song with a mix made from its tracks
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let song = try await SongImporter(library: workspace.library, separator: FakeSeparator())
            .importSong(from: source)
        let mixes = song.appending(path: "mixes", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: mixes, withIntermediateDirectories: true)
        try Data().write(to: mixes.appending(path: "Song - no guitar.m4a"))
        let trash = FakeTrash(in: workspace)

        // Act: separated again
        _ = try await SongImporter(
            library: workspace.library, separator: FakeSeparator(), trashItem: trash.trash
        ).importSong(from: source)

        // Assert: made from the old tracks, so in the Trash, not kept as made
        #expect(trash.holds("Earlier mixes of Song/Song - no guitar.m4a"))
        #expect(!FileManager.default.fileExists(atPath: mixes.path(percentEncoded: false)))
    }

    /// A song's title, from its file's tags, names what goes to the Trash
    /// as one item there: a slash never makes a folder of it, nor a ".."
    /// takes it out of the Trash.
    @Test(arguments: [
        ("AC/DC", "Earlier mixes of AC-DC"), ("../../x", "Earlier mixes of ..-..-x"),
    ])
    func aTitleNamesOneItemInTheTrash(title: String, named: String) async throws {
        // Arrange: a song with a mix, titled `title` by its tags
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try await workspace.writeTaggedSong(
            named: "Song.m4a", title: title, artist: "The Tide", artwork: Data())
        let song = try await SongImporter(library: workspace.library, separator: FakeSeparator())
            .importSong(from: source)
        let mixes = SongFolder.mixes(in: song)
        try FileManager.default.createDirectory(at: mixes, withIntermediateDirectories: true)
        try Data().write(to: mixes.appending(path: "Song - no guitar.m4a"))
        let trash = FakeTrash(in: workspace)

        // Act: separated again
        _ = try await SongImporter(
            library: workspace.library, separator: FakeSeparator(), trashItem: trash.trash
        ).importSong(from: source)

        // Assert: one item in the Trash, its mix inside
        #expect(trash.names == [named])
        #expect(trash.holds("\(named)/Song - no guitar.m4a"))
    }

    @Test func separatingAgainOnADiskWithoutATrashPutsTheOldMixesAside() async throws {
        // Arrange: a song with a mix, on a disk without a Trash
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let song = try await SongImporter(library: workspace.library, separator: FakeSeparator())
            .importSong(from: source)
        let mixes = SongFolder.mixes(in: song)
        try FileManager.default.createDirectory(at: mixes, withIntermediateDirectories: true)
        try Data().write(to: mixes.appending(path: "Song - no guitar.m4a"))

        // Act: separated again
        _ = try await SongImporter(
            library: workspace.library, separator: FakeSeparator(),
            trashItem: { _ in throw CocoaError(.featureUnsupported) }
        ).importSong(from: source)

        // Assert: aside in the song's folder, where Export doesn't count
        // them; nothing deleted
        let aside = song.appending(path: "Earlier mixes/Song - no guitar.m4a")
        #expect(FileManager.default.fileExists(atPath: aside.path(percentEncoded: false)))
        #expect(!FileManager.default.fileExists(atPath: mixes.path(percentEncoded: false)))
    }

    @Test func aFailureAsTracksAreReplacedPutsTheMixesBack() async throws {
        // Arrange: a song with a mix
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let song = try await SongImporter(library: workspace.library, separator: FakeSeparator())
            .importSong(from: source)
        let mix = SongFolder.mixes(in: song).appending(path: "Song - no guitar.m4a")
        try FileManager.default.createDirectory(
            at: mix.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: mix)
        let importer = SongImporter(
            library: workspace.library, separator: FakeSeparator(),
            moveItem: FileMoves(failing: .only(3)).move)

        // Act: separated again, the new tracks fail to move in
        await #expect(throws: CocoaError.self) {
            _ = try await importer.importSong(from: source)
        }

        // Assert: the mixes, as they were, still made from the tracks
        #expect(FileManager.default.fileExists(atPath: mix.path(percentEncoded: false)))
    }
}
