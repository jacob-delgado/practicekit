import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Testing

/// What an import's crash leaves is swept: this Mac's as a window opens,
/// deleted, but tracks an earlier build set aside, which go to the Trash;
/// another Mac's, or a released version's, only once no import could
/// still be going, and never deleted. Each sweep says what it did.
@MainActor
struct ImportSweepTests {
    /// Past any import still going on any Mac: a Mac asleep mid-import
    /// for a week finishes it as it wakes.
    static let pastAnyImport = Date.now.addingTimeInterval(8 * 24 * 60 * 60)

    @Test func aDiskWithoutATrashKeepsTheTracksAnEarlierBuildSetAside() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let mac = UUID().uuidString
        try Self.tracksSetAside(in: workspace, on: mac)
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            launch: ImportLaunch(on: mac), trashItem: { _ in throw CocoaError(.featureUnsupported) }
        )

        // Act
        let swept = await importer.sweepEarlierLaunches()

        // Assert: kept where they are, for a later sweep
        #expect(workspace.leftovers.contains { $0.hasSuffix("/drums.flac") })
        #expect(swept == SweptTracks())
    }

    @Test func aSweepLeavesAnotherMacsImportsAlone() async throws {
        // Arrange: tracks aside on another Mac, the library shared or synced
        let workspace = try Workspace()
        defer { workspace.remove() }
        try Self.tracksSetAside(in: workspace, on: UUID().uuidString)
        let trash = FakeTrash(in: workspace)

        // Act: this Mac opens the library, within a week
        let swept = await Self.sweep(
            workspace, on: UUID().uuidString, trash: trash, at: .now.addingTimeInterval(86_400))

        // Assert: left for the Mac importing them, as it may be still
        #expect(!workspace.leftovers.isEmpty)
        #expect(trash.names.isEmpty)
        #expect(swept == SweptTracks())
    }

    @Test func anotherMacsTracksGoToTheTrashOnceNoImportCouldBeGoing() async throws {
        // Arrange: tracks aside on another Mac, or on this one before
        // Migration Assistant gave it a new name
        let workspace = try Workspace()
        defer { workspace.remove() }
        let stems = try Self.tracksSetAside(in: workspace, on: UUID().uuidString)
        let trash = FakeTrash(in: workspace)

        // Act: this Mac opens the library over a week later
        let swept = await Self.sweep(
            workspace, on: UUID().uuidString, trash: trash, at: Self.pastAnyImport)

        // Assert: in the Trash, whole, and said
        #expect(trash.holds("Tracks from an interrupted import/replaced/\(stems)/drums.flac"))
        #expect(workspace.leftovers.isEmpty)
        #expect(swept.trashed.count == 1)
    }

    /// A week counts from the newest change anywhere in it: a folder made
    /// long ago can hold a file another Mac wrote this week.
    @Test func whatAnotherMacChangedThisWeekIsLeftThoughItsFolderIsOld() async throws {
        // Arrange: another Mac's import, its folders old, one file in it
        // written a day before this Mac opens the library
        let workspace = try Workspace()
        defer { workspace.remove() }
        let left = ".importing/\(UUID())/\(UUID())/\(UUID())"
        try Self.leave("drums.flac", at: "\(left)/replaced/stems-1", in: workspace)
        try Self.leave("bass.flac", at: "\(left)/replaced/stems-1", in: workspace)
        let recent = workspace.library.folder.appending(path: "\(left)/replaced/stems-1/bass.flac")
        try FileManager.default.setAttributes(
            [.modificationDate: Self.pastAnyImport.addingTimeInterval(-86_400)],
            ofItemAtPath: recent.path(percentEncoded: false))
        let trash = FakeTrash(in: workspace)

        // Act
        let swept = await Self.sweep(
            workspace, on: UUID().uuidString, trash: trash, at: Self.pastAnyImport)

        // Assert: left whole, as that Mac may be importing it still
        #expect(trash.names.isEmpty)
        #expect(workspace.leftovers.count == 2)
        #expect(swept == SweptTracks())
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
        let swept = await Self.sweep(
            workspace, on: UUID().uuidString, trash: trash, at: Self.pastAnyImport)

        // Assert: it can't be known to be done with, so it is found there
        #expect(trash.holds("Tracks from an interrupted import/stems/drums.flac"))
        #expect(workspace.leftovers.isEmpty)
        #expect(swept.trashed.count == 1)
    }

    @Test func aNewSongAnotherMacLeftGoesToTheTrashNotDeleted() async throws {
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
        let swept = await Self.sweep(
            workspace, on: UUID().uuidString, trash: trash, at: Self.pastAnyImport)

        // Assert: found there, and said
        #expect(trash.holds("Tracks from an interrupted import/\(id)/stems-1/drums.flac"))
        #expect(workspace.leftovers.isEmpty)
        #expect(swept.trashed.count == 1)
    }

    @Test(arguments: [false, true])
    func tracksAnEarlierVersionLeftGoToTheTrashOnceNoImportCouldBeGoing(
        pastAnyImport: Bool
    ) async throws {
        // Arrange: a song's only tracks, maybe, left where released
        // versions assembled them
        let workspace = try Workspace()
        defer { workspace.remove() }
        let left = workspace.library.folder.appending(path: ".importing/\(UUID())/stems")
        try FileManager.default.createDirectory(at: left, withIntermediateDirectories: true)
        try Data(count: 1_000).write(to: left.appending(path: "drums.flac"))
        let trash = FakeTrash(in: workspace)

        // Act
        let swept = await Self.sweep(
            workspace, on: UUID().uuidString, trash: trash,
            at: pastAnyImport ? Self.pastAnyImport : .now)

        // Assert: in the Trash once no import could be going; never deleted
        #expect(
            trash.holds("Tracks from an interrupted import/stems/drums.flac") == pastAnyImport)
        #expect(workspace.leftovers.isEmpty == pastAnyImport)
        #expect(swept.trashed.count == (pastAnyImport ? 1 : 0))
    }

    @Test func whatAnotherMacLeftGoesToTheTrashWhole() async throws {
        // Arrange: another Mac's import, its song's tracks moved aside, with
        // what a later layout keeps there too
        let workspace = try Workspace()
        defer { workspace.remove() }
        let id = SongID().folderName
        let left = ".importing/\(UUID())/\(UUID())/\(UUID())"
        try Self.leave("drums.flac", at: "\(left)/replaced/stems-1", in: workspace)
        try Self.leave("drums.flac", at: "\(left)/\(id)/stems-2", in: workspace)
        try Self.leave("progress", at: left, in: workspace)
        try Data(id.utf8).write(to: workspace.library.folder.appending(path: "\(left)/song"))
        let trash = FakeTrash(in: workspace)

        // Act
        let swept = await Self.sweep(
            workspace, on: UUID().uuidString, trash: trash, at: Self.pastAnyImport)

        // Assert: all of it in the Trash, whole
        #expect(swept.trashed.count == 1)
        #expect(trash.holds("Tracks from an interrupted import/replaced/stems-1/drums.flac"))
        #expect(trash.holds("Tracks from an interrupted import/\(id)/stems-2/drums.flac"))
        #expect(trash.holds("Tracks from an interrupted import/progress"))
        #expect(workspace.leftovers.isEmpty)
    }

    @Test(arguments: [true, false])
    func whatAnEarlierBuildLeftIsReadAtItsOwnDepth(named: Bool) async throws {
        // Arrange: a song's tracks, aside where an earlier build of
        // PracticeKit staged them, with no folder for its Mac
        let workspace = try Workspace()
        defer { workspace.remove() }
        let left = ".importing/\(UUID())/\(UUID())"
        try Self.leave("drums.flac", at: "\(left)/replaced/stems-1", in: workspace)
        if named {
            try Data(SongID().folderName.utf8).write(
                to: workspace.library.folder.appending(path: "\(left)/song"))
        }
        let trash = FakeTrash(in: workspace)

        // Act
        let swept = await Self.sweep(
            workspace, on: UUID().uuidString, trash: trash, at: Self.pastAnyImport)

        // Assert: in the Trash, whole, as its working folder
        #expect(trash.holds("Tracks from an interrupted import/replaced/stems-1/drums.flac"))
        #expect(swept.trashed.count == 1)
        #expect(workspace.leftovers.isEmpty)
    }

    @Test func aFolderThatCantBeListedIsLeftWhole() async throws {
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
        let swept = await Self.sweep(
            workspace, on: UUID().uuidString, trash: trash, at: Self.pastAnyImport)

        // Assert: neither removed nor put in the Trash, as it may be full
        #expect(FileManager.default.fileExists(atPath: locked))
        #expect(trash.names.isEmpty)
        #expect(swept == SweptTracks())
    }

    @Test func aDiskWithoutATrashKeepsWhatAnEarlierVersionLeft() async throws {
        // Arrange: tracks an earlier version left, on a disk without a Trash
        let workspace = try Workspace()
        defer { workspace.remove() }
        let left = workspace.library.folder.appending(path: ".importing/\(UUID())/stems")
        try FileManager.default.createDirectory(at: left, withIntermediateDirectories: true)
        try Data(count: 1_000).write(to: left.appending(path: "drums.flac"))
        let importer = SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            trashItem: { _ in throw CocoaError(.featureUnsupported) })

        // Act
        let swept = await importer.sweepEarlierLaunches(at: Self.pastAnyImport)

        // Assert: kept where it is
        #expect(workspace.leftovers.count == 1)
        #expect(swept == SweptTracks())
    }

    @Test func aSweepLeavesAnImportOfThisRunAlone() async throws {
        // Arrange: another window opens the library as a song saves, its
        // sweep run to its end before the song's folder moves in
        let workspace = try Workspace()
        defer { workspace.remove() }
        let library = workspace.library
        let source = try workspace.writeSong(named: "Song.wav")
        let songs = workspace.songs
        let moves = FileMoves(failing: .from(Int.max)) { number in
            guard number == 1 else { return }
            let swept = DispatchSemaphore(value: 0)
            Task {
                await SongImporter(library: library, songs: songs, separator: FakeSeparator())
                    .sweepEarlierLaunches()
                swept.signal()
            }
            // The move, off the main actor, waits: the sweep runs while
            // the import's working folder is in use.
            swept.wait()
        }
        let importer = SongImporter(
            library: library, songs: songs, separator: FakeSeparator(), moveItem: moves.move)

        // Act
        _ = try await importer.importSong(from: source)

        // Assert
        #expect(try workspace.listed().first?.isPlayable == true)
    }

    /// A crash after the journal began a new song, before its folder
    /// moved in, leaves the song's record and its working folder: the
    /// sweep forgets the one, then deletes the other.
    @Test func aSweepForgetsTheNewSongOfAnImportACrashEnded() async throws {
        // Arrange: a run on this Mac that ended with a new song begun
        let workspace = try Workspace()
        defer { workspace.remove() }
        let mac = UUID().uuidString
        let song = SongID()
        let run = ".importing/\(mac)/\(UUID())"
        let left = "\(run)/\(UUID())"
        try Self.leave(
            "drums.flac", at: "\(left)/\(song.folderName)/stems-\(UUID().uuidString)",
            in: workspace)
        try Data(song.folderName.utf8).write(
            to: workspace.library.folder.appending(path: "\(left)/song"))
        try Self.leave(ImportLaunch.lockFileName, at: run, in: workspace)
        try workspace.songs.begin(
            FoundSong(id: song, title: "Song", recordingSeconds: 2, stemsID: UUID()))

        // Act
        await Self.sweep(workspace, on: mac)

        // Assert
        #expect(workspace.songs.calls == ["begin", "abandon"])
        #expect(workspace.songs.songs.isEmpty)
        #expect(workspace.leftovers.isEmpty)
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
        await Self.sweep(workspace, on: mac)

        // Assert
        #expect(workspace.leftovers.isEmpty)
    }
}

/// The sweep tests' workspaces: tracks set aside, and what was left.
extension ImportSweepTests {
    /// Tracks an earlier build of PracticeKit, in a run on `mac` that has
    /// ended, set aside in `workspace`'s library as it replaced them, and
    /// stopped dead: the name of their folder.
    @discardableResult
    static func tracksSetAside(
        in workspace: Workspace, on mac: String, of song: SongID = SongID()
    ) throws -> String {
        let run = ".importing/\(mac)/\(UUID())"
        let left = "\(run)/\(UUID())"
        let stems = "stems-\(UUID().uuidString)"
        try leave("drums.flac", at: "\(left)/replaced/\(stems)", in: workspace)
        try Data(song.folderName.utf8).write(
            to: workspace.library.folder.appending(path: "\(left)/song"))
        try Data().write(
            to: workspace.library.folder.appending(path: "\(run)/\(ImportLaunch.lockFileName)"))
        return stems
    }

    /// Opens `workspace`'s library in a run of the app on `mac`, at `now`,
    /// as a window does, sweeping what earlier runs left to `trash`, the
    /// workspace's own unless given: never the Mac's. Returns what the
    /// sweep did.
    @discardableResult
    static func sweep(
        _ workspace: Workspace, on mac: String, trash: FakeTrash? = nil, at now: Date = .now
    ) async -> SweptTracks {
        await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator(),
            launch: ImportLaunch(on: mac),
            trashItem: (trash ?? FakeTrash(in: workspace)).trash
        ).sweepEarlierLaunches(at: now)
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
