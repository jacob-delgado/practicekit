import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Testing

/// Export Again, on an export's end where songs failed or Stop left
/// songs unexported: those songs exported again, as they are now, once
/// the cause is put right, only what they miss made.
@MainActor
@Suite(.timeLimit(.minutes(5)))
struct ExportAgainTests {
    private static let songs = ["Harbor Road", "Night Drive"]

    /// What a fake export was asked for, in order, and the tracks of
    /// each, its songs failing until they're put right.
    private final class Exported: @unchecked Sendable {
        // Written and read on the main actor only, by the runner's work
        // and the test.
        var songs: [String] = []
        var tracks: [UUID] = []
        var options: [String: SongExporter.Options] = [:]
        var failing: Set<String> = ["Night Drive"]
        var failure: any Error = SongExporter.Failure.songChanged
        /// The song on reaching which Stop is pressed, its mix unmade.
        var stopsAt: String?
        weak var runner: ExportRunner?
    }

    /// A runner whose export notes each song asked for in `exported`, and
    /// fails those it names as failing, each made of one mix; Stop is
    /// pressed on reaching the song it names.
    private static func runner(in workspace: Workspace, noting exported: Exported) -> ExportRunner {
        let runner = ExportRunner(library: workspace.library) { song, options, _ in
            let (fails, stops) = try await MainActor.run {
                exported.songs.append(song.name)
                exported.tracks.append(song.facts.stemsID)
                exported.options[song.name] = options
                let stops = exported.stopsAt == song.name
                if stops { try exported.runner?.stop() }
                return (exported.failing.contains(song.name), stops)
            }
            if fails { throw exported.failure }
            let made = stops ? [] : [URL(filePath: "/mixes/\(song.name).flac")]
            return SongExporter.Made(files: made, total: 1)
        }
        exported.runner = runner
        return runner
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

    /// The sheet open on an export of the songs ended with `problems`,
    /// stopped or not.
    private static func finished(problems: [String], stopped: Bool = false) throws -> ExportRun {
        var run = ExportRun()
        run.open()
        try run.start(songs: songs)
        var report = ExportReport()
        problems.forEach { report.add(problem: $0) }
        if stopped { report.stop() }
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

    /// After Stop, Export Again exports the songs that failed, the one
    /// stopped in hand and those never reached, in order.
    @Test func afterStopExportAgainExportsTheSongsNeverReachedToo() async throws {
        // Arrange: the second song fails, and Stop is pressed on the third
        let workspace = try Workspace()
        defer { workspace.remove() }
        let titles = ["Harbor Road", "Night Drive", "Low Tide", "Morning Light"]
        let songs = try titles.map { try Self.song($0, in: workspace) }
        let exported = Exported()
        exported.stopsAt = "Low Tide"
        let runner = Self.runner(in: workspace, noting: exported)
        runner.open()
        try await runner.start(songs, options: Self.options()).value
        exported.failing = []
        exported.stopsAt = nil

        // Act
        try await runner.exportAgain(current: songs).value

        // Assert
        #expect(exported.songs == titles.prefix(3) + ["Night Drive", "Low Tide", "Morning Light"])
        #expect(try Self.report(of: runner).summary == "Made 3 mixes.")
    }

    /// A song whose mixes couldn't take its new artwork is exported again
    /// by Export Again, its end offering it though every mix is made: the
    /// next try gives them the artwork, and the rest aren't asked again.
    @Test func aSongWhoseMixesCouldntTakeItsArtworkIsExportedAgain() async throws {
        // Arrange: Harbor Road's mix can't take its artwork the first time
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try Self.songs.map { try Self.song($0, in: workspace) }
        let mix = URL(filePath: "/mixes/Harbor Road.m4a")
        let asked = Exported()
        let runner = ExportRunner(library: workspace.library) { song, _, _ in
            let again = await MainActor.run {
                defer { asked.songs.append(song.name) }
                return asked.songs.contains(song.name)
            }
            guard song.name == "Harbor Road" else { return SongExporter.Made(files: [], total: 0) }
            return again
                ? SongExporter.Made(files: [], total: 0, givenArtwork: [mix])
                : SongExporter.Made(files: [], total: 0, artworkNotPut: [mix])
        }
        runner.open()
        try await runner.start(songs, options: Self.options()).value
        let offered = runner.run.offersExportAgain

        // Act
        try await runner.exportAgain(current: songs).value

        // Assert
        #expect(offered)
        #expect(asked.songs == Self.songs + ["Harbor Road"])
        #expect(try Self.report(of: runner).summary == "Gave 1 mix the new artwork.")
        #expect(!runner.run.offersExportAgain)
    }

    /// Stop leaves songs unexported, so its end offers Export Again,
    /// which exports the rest, though none failed.
    @Test func aStoppedExportOffersExportAgainForTheRest() async throws {
        // Arrange: Stop is pressed on the second song
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try Self.songs.map { try Self.song($0, in: workspace) }
        let exported = Exported()
        exported.failing = []
        exported.stopsAt = "Night Drive"
        let runner = Self.runner(in: workspace, noting: exported)
        runner.open()
        try await runner.start(songs, options: Self.options()).value
        let offered = runner.run.offersExportAgain
        exported.stopsAt = nil

        // Act
        try await runner.exportAgain(current: songs).value

        // Assert
        #expect(offered)
        #expect(exported.songs == Self.songs + ["Night Drive"])
    }

    /// With Replace mixes already made on, Export Again makes again none
    /// of the mixes the export made of a song before it failed.
    @Test func exportAgainKeepsTheMixesAFailedSongMadeThoughReplacing() async throws {
        // Arrange: the second song fails after making one of its mixes
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try Self.songs.map { try Self.song($0, in: workspace) }
        let exported = Exported()
        exported.failure = SongExporter.Interrupted(
            done: 1, kept: [URL(filePath: "/mixes/Night Drive - drums only.flac")], total: 2,
            cause: CocoaError(.fileWriteOutOfSpace))
        let runner = Self.runner(in: workspace, noting: exported)
        var options = Self.options()
        options.replacesExisting = true
        runner.open()
        try await runner.start(songs, options: options).value
        exported.failing = []

        // Act
        try await runner.exportAgain(current: songs).value

        // Assert
        let again = try #require(exported.options["Night Drive"])
        #expect(again.replacesExisting)
        #expect(again.keeps == ["Night Drive - drums only.flac"])
    }

    /// Replacing the mixes already made, a mix the options keep isn't made
    /// again, and every other is.
    @Test func aMixKeptIsntMadeAgainWhenReplacing() async throws {
        // Arrange: every mix made
        let workspace = try Workspace()
        defer { workspace.remove() }
        let source = try workspace.writeSong(named: "Harbor Road.wav")
        _ = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        )
        .importSong(from: source)
        let song = try #require(try workspace.listed().first)
        var options = Self.options()
        let made = try await SongExporter(options: options, trashItem: workspace.trash.trash)
            .export(song).files
        options.replacesExisting = true
        options.keeps = [try #require(made.first).lastPathComponent]

        // Act
        let pending = try options.pending(for: song)

        // Assert
        #expect(pending.count == made.count - 1)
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

    /// Only an end with a failure, or stopped, offers Export Again:
    /// nothing failed or left is nothing to do, and one ended can't start
    /// again while its mixes are copied or once its sheet closed.
    @Test func exportAgainIsOfferedOnlyWhereSongsFailedOrWereLeft() throws {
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
        let stopped = try Self.finished(problems: [], stopped: true)

        // Act
        let offered = (refused + [copying, try Self.finished(problems: [problem]), stopped]).map(
            \.offersExportAgain)

        // Assert
        #expect(offered == [false, false, false, false, false, true, true])
        for run in refused {
            var run = run
            #expect(throws: ExportRun.Refusal.nothingToExportAgain) {
                try run.startAgain(songs: Self.songs)
            }
        }
        #expect(throws: ExportRun.Refusal.copying) { try copying.startAgain(songs: Self.songs) }
    }
}
