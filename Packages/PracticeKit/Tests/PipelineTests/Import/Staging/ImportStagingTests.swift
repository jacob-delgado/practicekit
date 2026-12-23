import Foundation
import Library
import Pipeline
import Testing

/// Tracks made again replace a song's own only once whole and named by
/// the journal: the new are moved in beside the old, which play until the
/// journal names the new, and only then are the old deleted. A failure
/// before leaves the old as they were. The song's mixes, made from the old
/// tracks, never count as made after.
@MainActor
struct ImportStagingTests {
    /// A song imported into `workspace`'s library from `source`, its
    /// tracks marked so the same ones can be told apart: its folder, and
    /// the mark.
    private static func markedSong(
        from source: URL, in workspace: Workspace
    ) async throws -> (song: URL, mark: URL) {
        let song = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: source).folder
        let mark = try #require(SongFolder.stemsFolders(in: song).first).appending(path: "old")
        try Data().write(to: mark)
        return (song, mark)
    }

    @Test func aFailureAsTheNewTracksMoveInLeavesTheOld() async throws {
        // Arrange: a song in the library, its tracks marked
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let (song, mark) = try await Self.markedSong(from: source, in: workspace)
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            moveItem: FileMoves(failing: .only(1)).move)

        // Act: separated again, the new tracks fail to move in
        await #expect(throws: CocoaError.self) {
            _ = try await importer.importSong(from: source)
        }

        // Assert: the old tracks, as they were, and named; nothing left over
        #expect(FileManager.default.fileExists(atPath: mark.path(percentEncoded: false)))
        #expect(SongFolder.stemsFolders(in: song).count == 1)
        #expect(try workspace.listed().first?.isPlayable == true)
        #expect(workspace.leftovers.isEmpty)
    }

    @Test func aJournalThatCantNameTheNewTracksKeepsTheOld() async throws {
        // Arrange: a song in the library, its tracks marked, and a journal
        // that can't keep what is found
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let (song, mark) = try await Self.markedSong(from: source, in: workspace)
        let named = try #require(workspace.songs.ready.first?.value.stemsID)
        workspace.songs.failing = [.updateFound]
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator())

        // Act
        await #expect(throws: KeptSongs.Refused.self) {
            _ = try await importer.importSong(from: source)
        }

        // Assert: the old tracks play on, and the new are gone
        #expect(FileManager.default.fileExists(atPath: mark.path(percentEncoded: false)))
        #expect(SongFolder.stemsFolders(in: song).map(\.lastPathComponent) == ["stems-\(named)"])
        #expect(try workspace.listed().first?.isPlayable == true)
        #expect(workspace.leftovers.isEmpty)
    }

    @Test func theOldTracksGoOnceTheJournalNamesTheNew() async throws {
        // Arrange: a song in the library, its tracks marked
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let (song, mark) = try await Self.markedSong(from: source, in: workspace)
        var besideAsNamed: [URL] = []
        workspace.songs.onStep = { step in
            if step == .updateFound { besideAsNamed = SongFolder.stemsFolders(in: song) }
        }

        // Act: separated again
        _ = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: source)

        // Assert: both sets in the song as the journal named the new; then
        // the new alone
        let named = try #require(workspace.songs.ready.first?.value.stemsID)
        #expect(besideAsNamed.count == 2)
        #expect(SongFolder.stemsFolders(in: song).map(\.lastPathComponent) == ["stems-\(named)"])
        #expect(!FileManager.default.fileExists(atPath: mark.path(percentEncoded: false)))
        #expect(try workspace.listed().first?.isPlayable == true)
    }

    @Test func separatingAgainPutsTheSongsOldMixesInTheTrash() async throws {
        // Arrange: a song with a mix made from its tracks
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let song = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: source).folder
        let mixes = song.appending(path: "mixes", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: mixes, withIntermediateDirectories: true)
        try Data().write(to: mixes.appending(path: "Song - no guitar.m4a"))
        let trash = FakeTrash(in: workspace)

        // Act: separated again
        _ = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            trashItem: trash.trash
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
        let song = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: source).folder
        let mixes = SongFolder.mixes(in: song)
        try FileManager.default.createDirectory(at: mixes, withIntermediateDirectories: true)
        try Data().write(to: mixes.appending(path: "Song - no guitar.m4a"))
        let trash = FakeTrash(in: workspace)

        // Act: separated again
        _ = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            trashItem: trash.trash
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
        let song = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: source).folder
        let mixes = SongFolder.mixes(in: song)
        try FileManager.default.createDirectory(at: mixes, withIntermediateDirectories: true)
        try Data().write(to: mixes.appending(path: "Song - no guitar.m4a"))

        // Act: separated again
        _ = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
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
        let song = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: source).folder
        let mix = SongFolder.mixes(in: song).appending(path: "Song - no guitar.m4a")
        try FileManager.default.createDirectory(
            at: mix.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: mix)
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            moveItem: FileMoves(failing: .only(2)).move)

        // Act: separated again, the new tracks fail to move in
        await #expect(throws: CocoaError.self) {
            _ = try await importer.importSong(from: source)
        }

        // Assert: the mixes, as they were, still made from the tracks
        #expect(FileManager.default.fileExists(atPath: mix.path(percentEncoded: false)))
    }
}
