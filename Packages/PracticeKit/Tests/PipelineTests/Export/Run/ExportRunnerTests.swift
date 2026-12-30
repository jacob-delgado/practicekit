import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Testing

/// One window's export: the songs chosen, one after another, a song's
/// failure listed while the rest go on, until the last or Stop.
@MainActor
struct ExportRunnerTests {
    /// What a fake export was asked for, in order.
    private final class Exported: @unchecked Sendable {
        // Written and read on the main actor only, by the runner's work
        // and the test.
        var songs: [String] = []
    }

    /// A song titled `name` with a folder of its own in `workspace`'s
    /// library, and no stems: what a fake export needs.
    private static func song(_ name: String, in workspace: Workspace) throws -> Song {
        let id = SongID()
        let folder = SongFolder.folder(of: id, in: workspace.library)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return Song.untracked(id, in: folder, titled: name)
    }

    /// A song imported from a synthesized recording, as the library holds it.
    private static func importedSong(in workspace: Workspace) async throws -> Song {
        let file = try workspace.writeSong(named: "Morning.wav")
        _ = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        )
        .importSong(from: file)
        return try #require(try workspace.listed().first)
    }

    /// What each song's fake export saw of the run as it began.
    @MainActor
    private final class Watched {
        weak var runner: ExportRunner?
        var modes: [ExportRun.Mode] = []
    }

    /// What a fake export made: `count` mixes of `total`, all of them
    /// unless said.
    nonisolated private static func made(_ count: Int, of total: Int? = nil) -> SongExporter.Made {
        SongExporter.Made(
            files: (0..<count).map { URL(filePath: "/mixes/\($0).flac") }, total: total ?? count)
    }

    private static func options() -> SongExporter.Options {
        var options = SongExporter.Options()
        options.format = .flac
        options.slowerSpeeds = []
        return options
    }

    @Test func aSongsFailureIsListedAndTheRestStillExport() async throws {
        // Arrange: the second of three songs' mixes folder can't be read
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["Harbor Road", "Night Drive", "Low Tide"].map {
            try Self.song($0, in: workspace)
        }
        let exported = Exported()
        let runner = ExportRunner(library: workspace.library) { song, _, _ in
            await MainActor.run { exported.songs.append(song.name) }
            if song.name == "Night Drive" { throw SongExporter.Failure.mixesNotRead }
            return Self.made(2)
        }
        runner.open()

        // Act
        try await runner.start(songs, options: Self.options()).value

        // Assert
        guard case .finished(let report, _) = runner.run.mode else {
            Issue.record("Not finished: \(runner.run.mode)")
            return
        }
        #expect(exported.songs == ["Harbor Road", "Night Drive", "Low Tide"])
        #expect(report.filesMade == 4)
        #expect(report.problems == [ExportFailure.mixesNotRead.explanation(for: "Night Drive")])
        #expect(!report.wasStopped)
    }

    /// Each song begins counted after the mixes the songs before it
    /// made, toward the whole export's count.
    @Test func eachSongIsCountedAfterTheMixesBeforeIt() async throws {
        // Arrange: two songs of 3 and 4 mixes, 7 counted
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["Harbor Road", "Night Drive"].map { try Self.song($0, in: workspace) }
        let watched = Watched()
        let runner = ExportRunner(library: workspace.library) { @MainActor song, _, progress in
            if let mode = watched.runner?.run.mode { watched.modes.append(mode) }
            let mixes = song.name == "Harbor Road" ? 3 : 4
            progress(mixes, mixes)
            return Self.made(mixes)
        }
        watched.runner = runner
        runner.open()

        // Act
        try await runner.start(
            songs, options: Self.options(), counted: [songs[0].id: 3, songs[1].id: 4]
        ).value

        // Assert
        #expect(
            watched.modes == [
                .exporting(.init(song: "Harbor Road", songCount: 2, mixCount: 7)),
                .exporting(
                    .init(
                        song: "Night Drive", songNumber: 2, songCount: 2, madeBefore: 3,
                        mixCount: 7)),
            ])
    }

    /// The mixes a song made before it failed stay counted, in the bar,
    /// which never goes back, and in what the export made; its line says
    /// how far it got.
    @Test func mixesMadeBeforeASongFailedStayCounted() async throws {
        // Arrange: 8 and 2 mixes counted; the first song's disk fills
        // after 3
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["Harbor Road", "Night Drive"].map { try Self.song($0, in: workspace) }
        let watched = Watched()
        let runner = ExportRunner(library: workspace.library) { @MainActor song, _, progress in
            if let mode = watched.runner?.run.mode { watched.modes.append(mode) }
            guard song.name == "Harbor Road" else { return Self.made(2) }
            progress(3, 8)
            throw SongExporter.Interrupted(
                done: 3, kept: Self.made(3).files, total: 8,
                cause: CocoaError(.fileWriteOutOfSpace))
        }
        watched.runner = runner
        runner.open()

        // Act
        try await runner.start(
            songs, options: Self.options(), counted: [songs[0].id: 8, songs[1].id: 2]
        ).value

        // Assert: Night Drive begun after 3 of 5, and 5 made in all
        guard case .finished(let report, _) = runner.run.mode,
            case .exporting(let second) = watched.modes.last
        else {
            Issue.record("Not finished: \(runner.run.mode), \(watched.modes)")
            return
        }
        #expect(second.counted == "Song 2 of 2 · 3 of 5 mixes")
        #expect(report.filesMade == 5)
        #expect(
            report.problems == [
                ExportFailure.diskFull.explanation(for: "Harbor Road", made: 3, of: 8)
            ])
    }

    /// Stop pressed as the last song makes its last mix stops nothing:
    /// every mix is made, and the export isn't said to be stopped.
    @Test func stopDuringTheLastMixLeavesTheExportWhole() async throws {
        // Arrange: the only song's last mix in hand
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try Self.song("Harbor Road", in: workspace)
        let started = AsyncStream.makeStream(of: Void.self)
        let runner = ExportRunner(library: workspace.library) { _, _, _ in
            started.continuation.yield()
            await untilStopped()
            return Self.made(2)
        }
        runner.open()
        let work = try runner.start([song], options: Self.options())
        for await _ in started.stream { break }

        // Act
        try runner.stop()
        await work.value

        // Assert
        guard case .finished(let report, _) = runner.run.mode else {
            Issue.record("Not finished: \(runner.run.mode)")
            return
        }
        #expect(report.filesMade == 2)
        #expect(!report.wasStopped)
    }

    @Test func stopEndsTheExportAsStoppedOnceTheMixInHandIsMade() async throws {
        // Arrange: the first of two songs exporting, its mix in hand
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["Harbor Road", "Night Drive"].map { try Self.song($0, in: workspace) }
        let exported = Exported()
        let started = AsyncStream.makeStream(of: Void.self)
        let runner = ExportRunner(library: workspace.library) { song, _, _ in
            await MainActor.run { exported.songs.append(song.name) }
            started.continuation.yield()
            await untilStopped()
            return Self.made(1, of: 2)
        }
        runner.open()
        let work = try runner.start(songs, options: Self.options())
        for await _ in started.stream { break }

        // Act: stop, then wait for the mix in hand
        try runner.stop()
        let stopping = runner.run.mode
        await work.value

        // Assert
        guard case .stopping = stopping, case .finished(let report, _) = runner.run.mode else {
            Issue.record("Not stopping, then finished: \(stopping), \(runner.run.mode)")
            return
        }
        #expect(exported.songs == ["Harbor Road"])
        #expect(report.filesMade == 1)
        #expect(report.wasStopped)
    }

    @Test func oneSongsExportShowsItsMixesAndManySongsOffersToCopyThem() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["Harbor Road", "Night Drive"].map { try Self.song($0, in: workspace) }
        let makeMixes: ExportRunner.ExportSong = { song, _, _ in
            try FileManager.default.createDirectory(
                at: song.folder.appending(path: "mixes"), withIntermediateDirectories: true)
            return Self.made(1)
        }
        let one = ExportRunner(library: workspace.library, exportSong: makeMixes)
        let many = ExportRunner(library: workspace.library, exportSong: makeMixes)
        one.open()
        many.open()

        // Act
        try await one.start([songs[0]], options: Self.options()).value
        try await many.start(songs, options: Self.options()).value

        // Assert
        guard case .finished(_, let oneSongs) = one.run.mode,
            case .finished(_, let manySongs) = many.run.mode
        else {
            Issue.record("Not finished: \(one.run.mode), \(many.run.mode)")
            return
        }
        #expect(oneSongs == .inFolder(SongFolder.mixes(in: songs[0].folder)))
        #expect(manySongs == .ofSongs(.notCopied))
    }

    /// Moved to the Trash from another window or Settings as the export
    /// reaches it, a song is said to be gone, its folder never made again
    /// for the library to list, and none is offered to show.
    @Test func aSongMovedToTheTrashMeanwhileIsSkippedNotBroughtBack() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await Self.importedSong(in: workspace)
        try FileManager.default.removeItem(at: song.folder)
        let runner = ExportRunner(library: workspace.library, trashItem: workspace.trash.trash)
        runner.open()

        // Act
        try await runner.start([song], options: Self.options()).value

        // Assert
        guard case .finished(let report, let mixes) = runner.run.mode else {
            Issue.record("Not finished: \(runner.run.mode)")
            return
        }
        #expect(report.problems == [ExportFailure.songGone.explanation(for: song.name)])
        #expect(mixes == ExportRun.Mixes.none)
        #expect(!FileManager.default.fileExists(atPath: song.folder.path(percentEncoded: false)))
    }

    /// Each window has its own export: two exporting the same song at
    /// once both finish, and each mix is there once.
    @Test func aSecondWindowExportingTheSameSongLeavesEachMixOnce() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await Self.importedSong(in: workspace)
        let first = ExportRunner(library: workspace.library, trashItem: workspace.trash.trash)
        let second = ExportRunner(library: workspace.library, trashItem: workspace.trash.trash)
        first.open()
        second.open()

        // Act
        let firstWork = try first.start([song], options: Self.options())
        let secondWork = try second.start([song], options: Self.options())
        await firstWork.value
        await secondWork.value

        // Assert: no problem, every mix once, no working file left
        let reports = [first.run.mode, second.run.mode].compactMap { mode in
            if case .finished(let report, _) = mode { return report }
            return nil
        }
        let left = try FileManager.default.contentsOfDirectory(
            atPath: song.folder.appending(path: "mixes").path(percentEncoded: false))
        #expect(reports.count == 2)
        #expect(reports.allSatisfy { $0.problems.isEmpty })
        #expect(left.count == MixRecipe.all.count)
        #expect(!left.contains { $0.hasPrefix(".") })
    }

    @Test func aMixesFolderThatCantBeWrittenIsSaidSo() async throws {
        // Arrange: the song's mixes folder locked against writing
        let workspace = try Workspace()
        let song = try await Self.importedSong(in: workspace)
        let mixes = song.folder.appending(path: "mixes").path(percentEncoded: false)
        try FileManager.default.createDirectory(atPath: mixes, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: mixes)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: mixes)
            workspace.remove()
        }
        let runner = ExportRunner(library: workspace.library, trashItem: workspace.trash.trash)
        runner.open()

        // Act
        try await runner.start([song], options: Self.options()).value

        // Assert
        guard case .finished(let report, _) = runner.run.mode else {
            Issue.record("Not finished: \(runner.run.mode)")
            return
        }
        #expect(report.problems == [ExportFailure.notAllowed.explanation(for: song.name)])
    }

    @Test func exportIsRefusedWithTheSheetClosed() throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try Self.song("Harbor Road", in: workspace)
        let runner = ExportRunner(library: workspace.library) { _, _, _ in Self.made(1) }

        // Act & Assert
        #expect(throws: ExportRun.Refusal.notChoosing) {
            try runner.start([song], options: Self.options())
        }
    }
}

/// Returns once its task is cancelled, as Stop cancels the mix in hand,
/// holding no thread and spending no time meanwhile: a stream's wait ends
/// as its task is cancelled.
private func untilStopped() async {
    let (stopped, neverYields) = AsyncStream.makeStream(of: Never.self)
    for await _ in stopped {}
    neverYields.finish()
}
