import Foundation
import Library
import Pipeline
import Testing

/// What an import's crash leaves is swept: this Mac's as a window opens,
/// put back, or put in the Trash when the song can't be found; another
/// Mac's, or a released version's, only once no import could still be
/// going, and never deleted. Each sweep says what it did.
struct ImportSweepTests {
    /// Past any import still going on any Mac: a Mac asleep mid-import
    /// for a week finishes it as it wakes.
    static let pastAnyImport = Date.now.addingTimeInterval(8 * 24 * 60 * 60)

    @Test func tracksCaughtAsideByACrashGoBackAtTheNextLaunch() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let mac = UUID().uuidString
        let (_, mark) = try await Self.tracksCaughtAside(in: workspace, on: mac)

        // Act: this run opens the library
        let swept = Self.sweep(workspace, on: mac)

        // Assert: back, and said
        #expect(FileManager.default.fileExists(atPath: mark.path(percentEncoded: false)))
        #expect(try LibraryScanner.songs(in: workspace.library).first?.isPlayable == true)
        #expect(workspace.leftovers.isEmpty)
        #expect(swept.putBack == ["Song"])
        #expect(swept.trashed.isEmpty)
        #expect(
            swept.sentence
                == "An import that was interrupted had set Song's tracks aside; they're back in place."
        )
    }

    @Test func tracksCaughtAsideInThisRunGoBackAtTheNextSweep() async throws {
        // Arrange: caught aside in this run, as a window opens later
        let workspace = try Workspace()
        defer { workspace.remove() }
        let launch = ImportLaunch(on: UUID().uuidString)
        let (_, mark) = try await Self.tracksCaughtAside(in: workspace, in: launch)

        // Act
        let swept = SongImporter(
            library: workspace.library, separator: FakeSeparator(), launch: launch
        ).sweepEarlierLaunches()

        // Assert
        #expect(FileManager.default.fileExists(atPath: mark.path(percentEncoded: false)))
        #expect(swept.putBack == ["Song"])
    }

    @Test func tracksWhoseSongWasMovedAwayGoToTheTrash() async throws {
        // Arrange: the song's folder moved out of the library before the
        // next launch
        let workspace = try Workspace()
        defer { workspace.remove() }
        let mac = UUID().uuidString
        let (song, mark) = try await Self.tracksCaughtAside(in: workspace, on: mac)
        try FileManager.default.moveItem(at: song, to: workspace.url.appending(path: "Moved"))
        let trash = FakeTrash(in: workspace)

        // Act
        let swept = Self.sweep(workspace, on: mac, trash: trash)

        // Assert: found in the Trash, not deleted, and said; nothing left
        // hidden
        let stems = mark.deletingLastPathComponent().lastPathComponent
        #expect(trash.names == ["Earlier tracks of a song"])
        #expect(trash.holds("Earlier tracks of a song/\(stems)/old"))
        #expect(workspace.leftovers.isEmpty)
        #expect(swept.trashed.map(\.lastPathComponent) == ["Earlier tracks of a song"])
        #expect(
            swept.sentence
                == "Tracks an interrupted import left are in the Trash, as “Earlier tracks of a song”."
        )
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
        #expect(try LibraryScanner.songs(in: workspace.library).map(\.name) == ["Song"])
        #expect(
            try FileManager.default.contentsOfDirectory(
                atPath: workspace.library.folder.path(percentEncoded: false)
            ).filter { !$0.hasPrefix(".") } == ["Songs"])
        #expect(workspace.leftovers.isEmpty)
    }

    @Test func aSweepLeavesAnotherMacsImportsAlone() async throws {
        // Arrange: tracks aside on another Mac, the library shared or synced
        let workspace = try Workspace()
        defer { workspace.remove() }
        let (_, mark) = try await Self.tracksCaughtAside(in: workspace, on: UUID().uuidString)

        // Act: this Mac opens the library, within a week
        let swept = Self.sweep(
            workspace, on: UUID().uuidString, at: .now.addingTimeInterval(86_400))

        // Assert: left for the Mac importing them, as it may be still
        #expect(!FileManager.default.fileExists(atPath: mark.path(percentEncoded: false)))
        #expect(!workspace.leftovers.isEmpty)
        #expect(swept == SweptTracks())
    }

    @Test func anotherMacsTracksGoBackOnceNoImportCouldBeGoing() async throws {
        // Arrange: tracks aside on another Mac, or on this one before
        // Migration Assistant gave it a new name
        let workspace = try Workspace()
        defer { workspace.remove() }
        let (_, mark) = try await Self.tracksCaughtAside(in: workspace, on: UUID().uuidString)

        // Act: this Mac opens the library over a week later
        let swept = Self.sweep(workspace, on: UUID().uuidString, at: Self.pastAnyImport)

        // Assert: put back, and said
        #expect(FileManager.default.fileExists(atPath: mark.path(percentEncoded: false)))
        #expect(workspace.leftovers.isEmpty)
        #expect(swept.putBack == ["Song"])
    }

    @Test func whatAnotherMacLeftGoesToTheTrashNotDeleted() async throws {
        // Arrange: another Mac's import stopped dead as it wrote its tracks
        let workspace = try Workspace()
        defer { workspace.remove() }
        let left = workspace.library.folder.appending(
            path: ".importing/\(UUID())/\(UUID())/\(UUID())/stems")
        try FileManager.default.createDirectory(at: left, withIntermediateDirectories: true)
        try Data(count: 1_000).write(to: left.appending(path: "drums.flac"))
        let trash = FakeTrash(in: workspace)

        // Act
        let swept = Self.sweep(
            workspace, on: UUID().uuidString, trash: trash, at: Self.pastAnyImport)

        // Assert: it can't be known to be done with, so it is found there
        #expect(trash.holds("Tracks from an interrupted import/stems/drums.flac"))
        #expect(workspace.leftovers.isEmpty)
        #expect(swept.trashed.count == 1)
    }

    @Test func aNewSongAnotherMacLeftGoesToTheTrashNotDeleted() throws {
        // Arrange: another Mac's import of a new song stopped dead as it
        // wrote its tracks
        let workspace = try Workspace()
        defer { workspace.remove() }
        let id = UUID().uuidString
        let left = ".importing/\(UUID())/\(UUID())/\(UUID())"
        try Self.leave("drums.flac", at: "\(left)/\(id)/stems-1", in: workspace)
        try Data(id.utf8).write(to: workspace.library.folder.appending(path: "\(left)/song"))
        let trash = FakeTrash(in: workspace)

        // Act
        let swept = Self.sweep(
            workspace, on: UUID().uuidString, trash: trash, at: Self.pastAnyImport)

        // Assert: found there, and said
        #expect(trash.holds("Tracks from an interrupted import/\(id)/stems-1/drums.flac"))
        #expect(workspace.leftovers.isEmpty)
        #expect(swept.trashed.count == 1)
    }

    @Test(arguments: [false, true])
    func tracksAnEarlierVersionLeftGoToTheTrashOnceNoImportCouldBeGoing(
        pastAnyImport: Bool
    ) throws {
        // Arrange: a song's only tracks, maybe, left where released
        // versions assembled them
        let workspace = try Workspace()
        defer { workspace.remove() }
        let left = workspace.library.folder.appending(path: ".importing/\(UUID())/stems")
        try FileManager.default.createDirectory(at: left, withIntermediateDirectories: true)
        try Data(count: 1_000).write(to: left.appending(path: "drums.flac"))
        let trash = FakeTrash(in: workspace)

        // Act
        let swept = Self.sweep(
            workspace, on: UUID().uuidString, trash: trash,
            at: pastAnyImport ? Self.pastAnyImport : .now)

        // Assert: in the Trash once no import could be going; never deleted
        #expect(
            trash.holds("Tracks from an interrupted import/stems/drums.flac") == pastAnyImport)
        #expect(workspace.leftovers.isEmpty == pastAnyImport)
        #expect(swept.trashed.count == (pastAnyImport ? 1 : 0))
    }

    @Test func whatAnotherMacLeftGoesToTheTrashWholeOnceItsTracksAreBack() throws {
        // Arrange: another Mac's import, its song's tracks moved aside, with
        // what a later layout keeps there too
        let workspace = try Workspace()
        defer { workspace.remove() }
        let (id, song) = try Self.song(titled: "Song", in: workspace)
        let left = ".importing/\(UUID())/\(UUID())/\(UUID())"
        try Self.leave("drums.flac", at: "\(left)/replaced/stems-1", in: workspace)
        try Self.leave("drums.flac", at: "\(left)/\(id)/stems-2", in: workspace)
        try Self.leave("progress", at: left, in: workspace)
        try Data(id.utf8).write(to: workspace.library.folder.appending(path: "\(left)/song"))
        let trash = FakeTrash(in: workspace)

        // Act
        let swept = Self.sweep(
            workspace, on: UUID().uuidString, trash: trash, at: Self.pastAnyImport)

        // Assert: the song's tracks back; the rest in the Trash, whole
        #expect(swept.putBack == ["Song"])
        #expect(
            FileManager.default.fileExists(
                atPath: song.appending(path: "stems-1/drums.flac").path(percentEncoded: false)))
        #expect(trash.holds("Tracks from an interrupted import of Song/\(id)/stems-2/drums.flac"))
        #expect(trash.holds("Tracks from an interrupted import of Song/progress"))
        #expect(workspace.leftovers.isEmpty)
    }

    @Test(arguments: [true, false])
    func whatAnEarlierBuildLeftIsReadAtItsOwnDepth(named: Bool) throws {
        // Arrange: a song's only tracks, aside where an earlier build of
        // PracticeKit staged them, with no folder for its Mac
        let workspace = try Workspace()
        defer { workspace.remove() }
        let (id, song) = try Self.song(titled: "Song", in: workspace)
        let left = ".importing/\(UUID())/\(UUID())"
        try Self.leave("drums.flac", at: "\(left)/replaced/stems-1", in: workspace)
        if named {
            try Data(id.utf8).write(to: workspace.library.folder.appending(path: "\(left)/song"))
        }
        let trash = FakeTrash(in: workspace)

        // Act
        let swept = Self.sweep(
            workspace, on: UUID().uuidString, trash: trash, at: Self.pastAnyImport)

        // Assert: back in their song, or in the Trash without its name
        let back = song.appending(path: "stems-1/drums.flac").path(percentEncoded: false)
        #expect(FileManager.default.fileExists(atPath: back) == named)
        #expect(
            trash.holds("Tracks from an interrupted import/replaced/stems-1/drums.flac") == !named)
        #expect(swept.putBack == (named ? ["Song"] : []))
        #expect(workspace.leftovers.isEmpty)
    }

    @Test func aFolderThatCantBeListedIsLeftWhole() throws {
        // Arrange: another Mac's launch, which this Mac can't open
        let workspace = try Workspace()
        defer { workspace.remove() }
        let launch = ".importing/\(UUID())/\(UUID())"
        try Self.leave("drums.flac", at: "\(launch)/\(UUID())/stems", in: workspace)
        let locked = workspace.library.folder.appending(path: launch).path(percentEncoded: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked)
        defer {
            do {
                try FileManager.default.setAttributes(
                    [.posixPermissions: 0o755], ofItemAtPath: locked)
            } catch {
                // The workspace's removal then says so.
            }
        }
        let trash = FakeTrash(in: workspace)

        // Act
        let swept = Self.sweep(
            workspace, on: UUID().uuidString, trash: trash, at: Self.pastAnyImport)

        // Assert: neither removed nor put in the Trash, as it may be full
        #expect(FileManager.default.fileExists(atPath: locked))
        #expect(trash.names.isEmpty)
        #expect(swept == SweptTracks())
    }

    @Test func aDiskWithoutATrashKeepsWhatAnEarlierVersionLeft() throws {
        // Arrange: tracks an earlier version left, on a disk without a Trash
        let workspace = try Workspace()
        defer { workspace.remove() }
        let left = workspace.library.folder.appending(path: ".importing/\(UUID())/stems")
        try FileManager.default.createDirectory(at: left, withIntermediateDirectories: true)
        try Data(count: 1_000).write(to: left.appending(path: "drums.flac"))
        let importer = SongImporter(
            library: workspace.library, separator: FakeSeparator(),
            trashItem: { _ in throw CocoaError(.featureUnsupported) })

        // Act
        let swept = importer.sweepEarlierLaunches(at: Self.pastAnyImport)

        // Assert: kept where it is
        #expect(workspace.leftovers.count == 1)
        #expect(swept == SweptTracks())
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
        let launch = ".importing/\(mac)/\(UUID())"
        try Self.leave("drums.flac", at: "\(launch)/\(UUID())/stems", in: workspace)
        try Self.leave(ImportLaunch.lockFileName, at: launch, in: workspace)

        // Act
        Self.sweep(workspace, on: mac)

        // Assert
        #expect(workspace.leftovers.isEmpty)
    }
}

/// The sweep tests' workspaces: songs caught aside, and what was left.
extension ImportSweepTests {
    /// A song imported into `workspace`'s library, its tracks marked
    /// (`mark`), then separated again in an earlier run of the app on
    /// `mac`, which stopped dead once the old tracks were moved aside.
    static func tracksCaughtAside(
        in workspace: Workspace, on mac: String
    ) async throws -> (song: URL, mark: URL) {
        try await tracksCaughtAside(in: workspace, in: ImportLaunch(on: mac))
    }

    /// A song imported into `workspace`'s library, its tracks marked
    /// (`mark`), then separated again in `launch`, whose moves stopped
    /// once the old tracks were moved aside.
    static func tracksCaughtAside(
        in workspace: Workspace, in launch: ImportLaunch
    ) async throws -> (song: URL, mark: URL) {
        let source = try workspace.writeSong(named: "Song.wav")
        let song = try await SongImporter(library: workspace.library, separator: FakeSeparator())
            .importSong(from: source)
        let mark = try #require(SongFolder.stemsFolders(in: song).first).appending(path: "old")
        try Data().write(to: mark)
        let crashed = SongImporter(
            library: workspace.library, separator: FakeSeparator(), launch: launch,
            moveItem: FileMoves(failing: .from(2)).move)
        await #expect(throws: CocoaError.self) {
            _ = try await crashed.importSong(from: source)
        }
        return (song, mark)
    }

    /// Opens `workspace`'s library in a run of the app on `mac`, at `now`,
    /// as a window does, sweeping what earlier runs left to `trash`, the
    /// workspace's own unless given: never the Mac's. Returns what the
    /// sweep did.
    @discardableResult
    static func sweep(
        _ workspace: Workspace, on mac: String, trash: FakeTrash? = nil, at now: Date = .now
    ) -> SweptTracks {
        SongImporter(
            library: workspace.library, separator: FakeSeparator(), launch: ImportLaunch(on: mac),
            trashItem: (trash ?? FakeTrash(in: workspace)).trash
        ).sweepEarlierLaunches(at: now)
    }

    /// A song titled `title`, without tracks, in `workspace`'s library:
    /// its ID's spelling, and its folder.
    static func song(titled title: String, in workspace: Workspace) throws -> (String, URL) {
        let id = UUID().uuidString
        let song = workspace.library.folder.appending(
            path: "Songs/\(id)", directoryHint: .isDirectory)
        try SongInfo(title: title).save(to: SongInfo.url(in: song))
        return (id, song)
    }

    /// A file `name` at `path` in `workspace`'s library, as an import
    /// left it, its folders made as needed.
    static func leave(
        _ name: String, at path: String, in workspace: Workspace
    ) throws {
        let folder = workspace.library.folder.appending(path: path, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(count: 1_000).write(to: folder.appending(path: name))
    }
}
