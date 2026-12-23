import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Testing

/// Export Again, on an export's end where songs failed: those songs
/// exported again, as they are now, once the cause is put right, only
/// what they miss made.
@MainActor
struct ExportAgainTests {
    private static let songs = ["Harbor Road", "Night Drive"]

    /// What a fake export was asked for, in order, and the tracks of
    /// each, its songs failing until they're put right.
    private final class Exported: @unchecked Sendable {
        // Written and read on the main actor only, by the runner's work
        // and the test.
        var songs: [String] = []
        var tracks: [UUID] = []
        var failing: Set<String> = ["Night Drive"]
    }

    /// A runner whose export notes each song asked for in `exported`, and
    /// fails those it names as failing, each made of one mix.
    private static func runner(in workspace: Workspace, noting exported: Exported) -> ExportRunner {
        ExportRunner(library: workspace.library) { song, _, _ in
            let fails = await MainActor.run {
                exported.songs.append(song.name)
                exported.tracks.append(song.facts.stemsID)
                return exported.failing.contains(song.name)
            }
            if fails { throw SongExporter.Failure.songChanged }
            return SongExporter.Made(files: [URL(filePath: "/mixes/\(song.name).flac")], total: 1)
        }
    }

    /// The report of the export ended.
    private static func report(of runner: ExportRunner) throws -> ExportReport {
        guard case .finished(let report, _) = runner.run.mode else {
            throw ExportAgainFailure.notFinished("\(runner.run.mode)")
        }
        return report
    }

    private enum ExportAgainFailure: Error {
        case notFinished(String)
    }

    private static func song(_ title: String, in workspace: Workspace) throws -> Song {
        let id = SongID()
        let folder = SongFolder.folder(of: id, in: workspace.library)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return Song.untracked(id, in: folder, titled: title)
    }

    private static func options() -> SongExporter.Options {
        var options = SongExporter.Options()
        options.format = .flac
        options.slowerSpeeds = []
        return options
    }

    /// The sheet open on an export of the songs ended with `problems`.
    private static func finished(problems: [String]) throws -> ExportRun {
        var run = ExportRun()
        run.open()
        try run.start(songs: songs)
        var report = ExportReport()
        problems.forEach { report.add(problem: $0) }
        run.end(with: report, mixes: .ofSongs(.notCopied))
        return run
    }

    /// Only the songs that failed are exported again, even where the
    /// export replaces the mixes already made: those that didn't fail
    /// have theirs.
    @Test func onlyTheSongsThatFailedAreExportedAgainWithTheirChoices() async throws {
        // Arrange: the second song fails, then is put right
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try Self.songs.map { try Self.song($0, in: workspace) }
        let exported = Exported()
        let runner = Self.runner(in: workspace, noting: exported)
        var options = Self.options()
        options.replacesExisting = true
        runner.open()
        try await runner.start(songs, options: options).value
        exported.failing = []

        // Act
        try await runner.exportAgain(current: songs).value

        // Assert
        let report = try Self.report(of: runner)
        #expect(exported.songs == Self.songs + ["Night Drive"])
        #expect(report.problems.isEmpty)
        #expect(report.summary == "Made 1 mix.")
    }

    /// A song separated again as it exported is exported again from its
    /// tracks now, not the ones the export began with, which are gone.
    @Test func aSongIsExportedAgainAsItIsNow() async throws {
        // Arrange: the second song is separated again as it exports
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try Self.songs.map { try Self.song($0, in: workspace) }
        let exported = Exported()
        let runner = Self.runner(in: workspace, noting: exported)
        runner.open()
        try await runner.start(songs, options: Self.options()).value
        exported.failing = []
        let separatedAgain = songs[1].setting(\.stemsID, to: UUID())

        // Act
        try await runner.exportAgain(current: [songs[0], separatedAgain]).value

        // Assert
        #expect(exported.tracks.last == separatedAgain.facts.stemsID)
        #expect(try Self.report(of: runner).problems.isEmpty)
    }

    /// A song that failed and is gone from the library since isn't
    /// exported again, and the end says so, with what to do.
    @Test func aSongGoneSinceIsSaidGoneNotExported() async throws {
        // Arrange: the second song fails, then goes to the Trash
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try Self.songs.map { try Self.song($0, in: workspace) }
        let exported = Exported()
        let runner = Self.runner(in: workspace, noting: exported)
        runner.open()
        try await runner.start(songs, options: Self.options()).value
        exported.failing = []

        // Act
        try await runner.exportAgain(current: [songs[0]]).value

        // Assert
        #expect(exported.songs == Self.songs)
        #expect(
            try Self.report(of: runner).problems == [
                ExportFailure.songGone.explanation(for: "Night Drive")
            ])
        #expect(runner.run.offersExportAgain)
    }

    @Test func exportAgainShowsTheSongsThatFailedExporting() throws {
        // Arrange
        var run = try Self.finished(problems: ["Night Drive couldn't be exported."])

        // Act
        try run.startAgain(songs: ["Night Drive"])

        // Assert
        #expect(run.mode == .exporting(.init(song: "Night Drive", songCount: 1)))
    }

    /// Only an end with a failure offers Export Again: nothing failed is
    /// nothing to put right, and one ended can't start again while its
    /// mixes are copied or once its sheet closed.
    @Test func exportAgainIsOfferedOnlyWhereSongsFailed() throws {
        // Arrange
        let problem = "Night Drive couldn't be exported."
        var choosing = ExportRun()
        choosing.open()
        var exporting = choosing
        try exporting.start(songs: Self.songs)
        var closed = try Self.finished(problems: [problem])
        try closed.close()
        var copying = try Self.finished(problems: [problem])
        try copying.startCopy()
        let refused = [choosing, exporting, try Self.finished(problems: []), closed]

        // Act
        let offered = (refused + [copying, try Self.finished(problems: [problem])]).map(
            \.offersExportAgain)

        // Assert
        #expect(offered == [false, false, false, false, false, true])
        for run in refused {
            var run = run
            #expect(throws: ExportRun.Refusal.nothingFailed) {
                try run.startAgain(songs: Self.songs)
            }
        }
        #expect(throws: ExportRun.Refusal.copying) { try copying.startAgain(songs: Self.songs) }
    }
}
