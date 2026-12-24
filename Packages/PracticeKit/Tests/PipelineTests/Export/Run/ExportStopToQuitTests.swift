import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Testing

/// Quit meeting the export's sheet: it closes the sheet on its choices
/// or an export's end, asks first while an export or a copy of its mixes
/// runs, and otherwise stops what stops already, asking nothing, so the
/// mix in hand is made or copied, and the sheet closes as it ends for
/// PracticeKit to quit.
@MainActor
struct ExportStopToQuitTests {
    private static let chosen = URL(filePath: "/Users/someone/Practice Mixes")
    private static let progress = ExportRun.Progress(
        song: "Harbor Road", songCount: 2, done: 3, total: 8)
    private static let copyProgress = MixesCopy.Progress(
        song: "Harbor Road", copied: 21, total: 112)

    /// The sheet open on its choices.
    private static func choosing() -> ExportRun {
        var run = ExportRun()
        run.open()
        return run
    }

    /// The sheet open on an export of two songs running, three of the
    /// first's eight mixes made.
    private static func exporting() throws -> ExportRun {
        var run = choosing()
        try run.start(songs: ["Harbor Road", "Night Drive"])
        run.count(made: 3, of: 8, onSong: 1)
        return run
    }

    /// The sheet open on that export stopping.
    private static func stopping() throws -> ExportRun {
        var run = try exporting()
        try run.stop()
        return run
    }

    /// The sheet open on a many-song export's end.
    private static func finished() throws -> ExportRun {
        var run = try exporting()
        run.end(with: ExportReport(), mixes: .ofSongs(.notCopied))
        return run
    }

    /// The sheet open on the export's mixes being copied, 21 of 112.
    private static func copying() throws -> ExportRun {
        var run = try finished()
        try run.startCopy()
        run.countCopy(copyProgress)
        return run
    }

    /// A song titled `title` with a folder of its own in `workspace`'s
    /// library, and no stems: what a stand-in export needs.
    private static func song(_ title: String, in workspace: Workspace) throws -> Song {
        let id = SongID()
        let folder = SongFolder.folder(of: id, in: workspace.library)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return Song.untracked(id, in: folder, titled: title)
    }

    /// The sheet open on that copy stopping.
    private static func copyStopping() throws -> ExportRun {
        var run = try copying()
        try run.stop()
        return run
    }

    @Test func quitStopsAnExportRunningOrStoppingForPracticeKitToQuit() throws {
        // Arrange
        var running = try Self.exporting()
        var stopping = try Self.stopping()

        // Act
        try running.stopToQuit()
        try stopping.stopToQuit()

        // Assert: the mix in hand goes on, where it was
        #expect(running.mode == .stoppingToQuit(Self.progress))
        #expect(stopping.mode == .stoppingToQuit(Self.progress))
        #expect(running.isOpen && stopping.isOpen)
    }

    @Test func quitStopsACopyOfTheMixesRunningOrStopping() throws {
        // Arrange
        var copying = try Self.copying()
        var stopping = try Self.copyStopping()

        // Act
        try copying.stopToQuit()
        try stopping.stopToQuit()

        // Assert: the mix in hand goes on, where it was
        let toQuit = ExportRun.Mode.finished(
            ExportReport(), mixes: .ofSongs(.stoppingToQuit(Self.copyProgress)))
        #expect(copying.mode == toQuit)
        #expect(stopping.mode == toQuit)
    }

    /// Quit stops only what its question, or its stop, finds running, so
    /// a stop with nothing running is refused, changing nothing.
    @Test func quitsStopWithNothingRunningIsRefused() throws {
        // Arrange
        let runs = [ExportRun(), Self.choosing(), try Self.finished()]

        // Act
        let stopped = runs.map { run in
            var stopped = run
            #expect(throws: ExportRun.Refusal.nothingToStop) { try stopped.stopToQuit() }
            return stopped
        }

        // Assert
        #expect(stopped == runs)
    }

    @Test func anExportStoppedToQuitCountsTheMixInHandAndEndsWithItsSheetClosed() throws {
        // Arrange
        var run = try Self.exporting()
        try run.stopToQuit()

        // Act
        run.count(made: 4, of: 8, onSong: 1)
        let counted = run.mode
        run.end(with: ExportReport(), mixes: .ofSongs(.notCopied))

        // Assert
        var four = Self.progress
        four.done = 4
        #expect(counted == .stoppingToQuit(four))
        #expect(run.mode == .finished(ExportReport(), mixes: .ofSongs(.notCopied)))
        #expect(!run.isOpen)
    }

    @Test func aCopyStoppedToQuitCountsTheMixInHandAndEndsWithItsSheetClosed() throws {
        // Arrange
        var run = try Self.copying()
        try run.stopToQuit()
        let copied = MixesCopy.Report(into: Self.chosen, copied: 22, of: 112, wasStopped: true)

        // Act
        run.countCopy(MixesCopy.Progress(song: "Harbor Road", copied: 22, total: 112))
        let counted = run.mode
        run.endCopy(with: copied)

        // Assert
        let twentyTwo = MixesCopy.Progress(song: "Harbor Road", copied: 22, total: 112)
        #expect(counted == .finished(ExportReport(), mixes: .ofSongs(.stoppingToQuit(twentyTwo))))
        #expect(run.mode == .finished(ExportReport(), mixes: .ofSongs(.copied(copied))))
        #expect(!run.isOpen)
    }

    @Test func aSheetStoppedToQuitStaysOpenAndStoppedTillItEnds() throws {
        // Arrange
        var exporting = try Self.exporting()
        try exporting.stopToQuit()
        var copying = try Self.copying()
        try copying.stopToQuit()
        let before = [exporting, copying]

        // Act: Stop, Quit again, and the sheet's command
        let pressed = before.map { stoppedToQuit in
            var run = stoppedToQuit
            #expect(throws: ExportRun.Refusal.nothingToStop) { try run.stop() }
            #expect(throws: ExportRun.Refusal.nothingToStop) { try run.stopToQuit() }
            run.open()
            return run
        }

        // Assert: nothing changes; closed by nothing but its end
        #expect(pressed == before)
        #expect(throws: ExportRun.Refusal.exporting) { try exporting.close() }
        #expect(throws: ExportRun.Refusal.copying) { try copying.close() }
        #expect(throws: ExportRun.Refusal.copying) { try copying.startCopy() }
        #expect(!copying.offersExportAgain)
        #expect(exporting.makingMixes == .stopping)
    }

    @Test func whatQuitDoesWithTheSheetAsItIs() throws {
        // Arrange
        var exportToQuit = try Self.exporting()
        try exportToQuit.stopToQuit()
        var copyToQuit = try Self.copying()
        try copyToQuit.stopToQuit()
        let runs = [
            ExportRun(), Self.choosing(), try Self.finished(), try Self.exporting(),
            try Self.stopping(), try Self.copying(), try Self.copyStopping(), exportToQuit,
            copyToQuit,
        ]

        // Act
        let atQuit = runs.map(\.atQuit)

        // Assert
        #expect(
            atQuit == [
                .nothingOpen, .closes, .closes, .asks(.export), .stops, .asks(.copy), .stops,
                .waits, .waits,
            ])
    }

    @Test func quitHandsBackTheExportsWorkWhichEndsWithTheSheetClosed() async throws {
        // Arrange: a song's export running, its mix in hand until stopped
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try Self.song("Harbor Road", in: workspace)
        let started = AsyncStream.makeStream(of: Void.self)
        let runner = ExportRunner(library: workspace.library) { _, _, _ in
            started.continuation.yield()
            while !Task.isCancelled { await Task.yield() }
            return SongExporter.Made(files: [], total: 2)
        }
        runner.open()
        try runner.start([song], options: SongExporter.Options())
        for await _ in started.stream { break }

        // Act
        let work = try #require(try runner.stopToQuit())
        let stopping = runner.run.mode
        await work.value

        // Assert
        guard case .stoppingToQuit = stopping, case .finished = runner.run.mode else {
            Issue.record("Not stopping to quit, then finished: \(stopping), \(runner.run.mode)")
            return
        }
        #expect(!runner.run.isOpen)
    }

    @Test func quitHandsBackTheWorkOfACopyWhichEndsWithTheSheetClosed() async throws {
        // Arrange: two songs' export ended, and the copy of their mixes begun
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["Harbor Road", "Night Drive"].map { try Self.song($0, in: workspace) }
        let runner = ExportRunner(library: workspace.library) { _, _, _ in
            SongExporter.Made(files: [], total: 0)
        }
        runner.open()
        try await runner.start(songs, options: SongExporter.Options()).value
        try runner.copyMixes(into: workspace.url.appending(path: "Practice Mixes"))

        // Act
        let work = try #require(try runner.stopToQuit())
        await work.value

        // Assert
        guard case .finished(_, .ofSongs(.copied)) = runner.run.mode else {
            Issue.record("The copy didn't end: \(runner.run.mode)")
            return
        }
        #expect(!runner.run.isOpen)
    }
}
