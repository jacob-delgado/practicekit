import Foundation
import Library
import Pipeline
import Testing

/// Tracks made again replace a song's own only once whole, and what a
/// crash leaves is swept at the next launch on the same Mac: put back,
/// or put in the Trash when the song can't be found, never deleted.
struct ImportStagingTests {
    @Test func aFailureAsTracksAreReplacedPutsTheOldBack() async throws {
        // Arrange: a song in the library, its tracks marked
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Song.wav")
        let song = try await SongImporter(library: workspace.library, separator: FakeSeparator())
            .importSong(from: source)
        let mark = song.appending(path: "stems/old")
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
    @Test func tracksCaughtAsideByACrashGoBackAtTheNextLaunch() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let mac = UUID().uuidString
        let (_, mark) = try await Self.tracksCaughtAside(in: workspace, on: mac)

        // Act: this run opens the library
        Self.sweep(workspace, on: mac)

        // Assert
        #expect(FileManager.default.fileExists(atPath: mark.path(percentEncoded: false)))
        #expect(try LibraryScanner.songs(in: workspace.library).first?.isPlayable == true)
        #expect(workspace.leftovers.isEmpty)
    }

    @Test func tracksWhoseSongWasRenamedGoToTheTrashNamedForIt() async throws {
        // Arrange: the song renamed in Finder before the next launch
        let workspace = try Workspace()
        defer { workspace.remove() }
        let mac = UUID().uuidString
        let (song, _) = try await Self.tracksCaughtAside(in: workspace, on: mac)
        try FileManager.default.moveItem(
            at: song, to: song.deletingLastPathComponent().appending(path: "Song (live)"))
        let trash = FakeTrash(in: workspace)

        // Act
        Self.sweep(workspace, on: mac, trash: trash)

        // Assert: found in the Trash, not deleted; nothing left hidden
        #expect(trash.names == ["Earlier tracks of Song"])
        #expect(trash.holds("Earlier tracks of Song/old"))
        #expect(workspace.leftovers.isEmpty)
    }

    @Test func tracksWhoseSongsNameWasLostGoToTheTrash() async throws {
        // Arrange: the song's name, written before the tracks were moved
        // aside, lost with the power
        let workspace = try Workspace()
        defer { workspace.remove() }
        let mac = UUID().uuidString
        _ = try await Self.tracksCaughtAside(in: workspace, on: mac)
        let name = try #require(workspace.leftovers.first { $0.hasSuffix("/song") })
        try Data().write(to: workspace.library.folder.appending(path: ".importing/\(name)"))
        let trash = FakeTrash(in: workspace)

        // Act
        Self.sweep(workspace, on: mac, trash: trash)

        // Assert: in the Trash; nothing new in the library
        #expect(trash.names == ["Earlier tracks of a song"])
        #expect(
            try FileManager.default.contentsOfDirectory(
                atPath: workspace.library.folder.path(percentEncoded: false)
            ).filter { !$0.hasPrefix(".") } == ["Song"])
        #expect(workspace.leftovers.isEmpty)
    }

    @Test func aSweepLeavesAnotherMacsImportsAlone() async throws {
        // Arrange: tracks aside on another Mac, the library shared or synced
        let workspace = try Workspace()
        defer { workspace.remove() }
        let (_, mark) = try await Self.tracksCaughtAside(in: workspace, on: UUID().uuidString)

        // Act: this Mac opens the library
        Self.sweep(workspace, on: UUID().uuidString)

        // Assert: left for the Mac importing them
        #expect(!FileManager.default.fileExists(atPath: mark.path(percentEncoded: false)))
        #expect(!workspace.leftovers.isEmpty)
    }

    @Test func aSweepLeavesAnImportOfThisRunAlone() async throws {
        // Arrange: another window opens the library as a song saves
        let workspace = try Workspace()
        defer { workspace.remove() }
        let library = workspace.library
        let source = try workspace.writeSong(named: "Song.wav")
        let moves = FileMoves(failing: .from(Int.max)) { number in
            if number == 1 {
                SongImporter(library: library, separator: FakeSeparator()).sweepEarlierLaunches()
            }
        }
        let importer = SongImporter(
            library: library, separator: FakeSeparator(), moveItem: moves.move)

        // Act
        _ = try await importer.importSong(from: source)

        // Assert
        #expect(try LibraryScanner.songs(in: library).first?.isPlayable == true)
    }

    @Test func aSweepDeletesWhatAnInterruptedImportLeft() async throws {
        // Arrange: tracks an import on this Mac was writing as it stopped dead
        let workspace = try Workspace()
        defer { workspace.remove() }
        let mac = UUID().uuidString
        let left = workspace.library.folder.appending(
            path: ".importing/\(mac)/\(UUID())/\(UUID())/stems")
        try FileManager.default.createDirectory(at: left, withIntermediateDirectories: true)
        try Data(count: 1_000).write(to: left.appending(path: "drums.flac"))

        // Act
        Self.sweep(workspace, on: mac)

        // Assert
        #expect(workspace.leftovers.isEmpty)
    }

    /// A song imported into `workspace`'s library, its tracks marked
    /// (`mark`), then separated again in an earlier run of the app on
    /// `mac`, which stopped dead once the old tracks were moved aside.
    private static func tracksCaughtAside(
        in workspace: Workspace, on mac: String
    ) async throws -> (song: URL, mark: URL) {
        let source = try workspace.writeSong(named: "Song.wav")
        let song = try await SongImporter(library: workspace.library, separator: FakeSeparator())
            .importSong(from: source)
        let mark = song.appending(path: "stems/old")
        try Data().write(to: mark)
        let crashed = SongImporter(
            library: workspace.library, separator: FakeSeparator(), launch: ImportLaunch(on: mac),
            moveItem: FileMoves(failing: .from(2)).move)
        await #expect(throws: CocoaError.self) {
            _ = try await crashed.importSong(from: source)
        }
        return (song, mark)
    }

    /// Opens `workspace`'s library in a run of the app on `mac`, as a
    /// window does, sweeping what earlier runs left; to `trash`, when given.
    private static func sweep(_ workspace: Workspace, on mac: String, trash: FakeTrash? = nil) {
        let launch = ImportLaunch(on: mac)
        let importer =
            if let trash {
                SongImporter(
                    library: workspace.library, separator: FakeSeparator(), launch: launch,
                    trashItem: trash.trash)
            } else {
                SongImporter(library: workspace.library, separator: FakeSeparator(), launch: launch)
            }
        importer.sweepEarlierLaunches()
    }
}
