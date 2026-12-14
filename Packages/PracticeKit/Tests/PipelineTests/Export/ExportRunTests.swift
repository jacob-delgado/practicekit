import Foundation
import Pipeline
import Testing

/// The Export Practice Mixes sheet and its export: open or closed, on the
/// choices, an export running or what it came to.
struct ExportRunTests {
    private static let folder = URL(filePath: "/Library/Harbor Road/mixes")

    /// The sheet open on its choices.
    private static func choosing() -> ExportRun {
        var run = ExportRun()
        run.open()
        return run
    }

    /// The sheet open on an export of `songs` running.
    private static func exporting(_ songs: [String] = ["Harbor Road"]) throws -> ExportRun {
        var run = choosing()
        try run.start(songs: songs)
        return run
    }

    /// The sheet open on an export of one song stopping.
    private static func stopping() throws -> ExportRun {
        var run = try exporting()
        run.stop()
        return run
    }

    /// The sheet open on what an export of one song came to.
    private static func finished() throws -> ExportRun {
        var run = try exporting()
        run.end(with: ExportReport(), folder: folder)
        return run
    }

    @Test func theSheetStartsClosed() {
        // Act
        let run = ExportRun()

        // Assert
        #expect(!run.isOpen)
        #expect(run.mode == .choosing)
    }

    @Test func theSheetOpensOnItsChoices() throws {
        // Arrange: closed on what the last export came to
        var run = try Self.finished()
        try run.close()

        // Act
        run.open()

        // Assert
        #expect(run.isOpen)
        #expect(run.mode == .choosing)
    }

    @Test func openingTheSheetDuringAnExportShowsIt() throws {
        // Arrange
        var run = try Self.exporting(["Harbor Road", "Night Drive"])
        run.reach("Night Drive", number: 2)
        let running = run

        // Act: Export Practice Mixes chosen again
        run.open()

        // Assert: the export goes on, shown
        #expect(run == running)
    }

    @Test func openingTheSheetAsAnExportStopsShowsIt() throws {
        // Arrange
        var run = try Self.stopping()
        let stopping = run

        // Act
        run.open()

        // Assert
        #expect(run == stopping)
    }

    @Test func anEndWithNoExportShownChangesNothing() {
        // Arrange
        var run = Self.choosing()

        // Act
        run.end(with: ExportReport(), folder: Self.folder)

        // Assert
        #expect(run == Self.choosing())
    }

    @Test func exportStartsOnTheFirstSongOfAll() throws {
        // Arrange
        var run = Self.choosing()

        // Act
        try run.start(songs: ["Harbor Road", "Night Drive"])

        // Assert
        #expect(run.mode == .exporting(.init(song: "Harbor Road", songNumber: 1, songCount: 2)))
    }

    @Test func exportIsRefusedWithTheSheetClosed() {
        // Arrange
        var run = ExportRun()

        // Act & Assert
        #expect(throws: ExportRun.Refusal.notChoosing) { try run.start(songs: ["Harbor Road"]) }
    }

    @Test func exportIsRefusedOffTheChoices() throws {
        // Arrange
        var running = try Self.exporting()
        var stopping = try Self.stopping()
        var ended = try Self.finished()

        // Act & Assert
        #expect(throws: ExportRun.Refusal.notChoosing) { try running.start(songs: ["Night Drive"]) }
        #expect(throws: ExportRun.Refusal.notChoosing) {
            try stopping.start(songs: ["Night Drive"])
        }
        #expect(throws: ExportRun.Refusal.notChoosing) { try ended.start(songs: ["Night Drive"]) }
    }

    @Test func eachSongAndItsMixesAreShownAsTheyCome() throws {
        // Arrange
        var run = try Self.exporting(["Harbor Road", "Night Drive"])

        // Act
        run.count(made: 8, of: 8)
        run.reach("Night Drive", number: 2)
        run.count(made: 3, of: 12)

        // Assert: the second song, its own mixes counted
        #expect(
            run.mode
                == .exporting(
                    .init(song: "Night Drive", songNumber: 2, songCount: 2, done: 3, total: 12)))
    }

    @Test func progressOffAnExportChangesNothing() throws {
        // Arrange
        let runs = [Self.choosing(), try Self.finished()]

        // Act
        let moved = runs.map { run in
            var moved = run
            moved.reach("Night Drive", number: 2)
            moved.count(made: 3, of: 12)
            return moved
        }

        // Assert
        #expect(moved == runs)
    }

    @Test func theExportEndsOnWhatItCameTo() throws {
        // Arrange
        var report = ExportReport()
        report.add(filesMade: 8)
        var run = try Self.exporting()

        // Act
        run.end(with: report, folder: Self.folder)

        // Assert
        #expect(run.mode == .finished(report, folder: Self.folder))
        #expect(run.isOpen)
    }

    @Test func cancelClosesTheSheet() throws {
        // Arrange
        var run = Self.choosing()

        // Act
        try run.close()

        // Assert
        #expect(!run.isOpen)
    }

    @Test func doneClosesTheSheetOnWhatItShowed() throws {
        // Arrange
        var run = try Self.finished()

        // Act
        try run.close()

        // Assert: it doesn't change as it slides away
        #expect(!run.isOpen)
        #expect(run.mode == .finished(ExportReport(), folder: Self.folder))
    }

    @Test func theSheetDoesntCloseWhileAnExportRunsOrStops() throws {
        // Arrange
        var running = try Self.exporting()
        var stopping = try Self.stopping()

        // Act & Assert
        #expect(throws: ExportRun.Refusal.exporting) { try running.close() }
        #expect(throws: ExportRun.Refusal.exporting) { try stopping.close() }
        #expect(running.isOpen && stopping.isOpen)
    }

    /// Stop ends an export once the mix in hand is made, which takes a
    /// moment: meanwhile the sheet says it is stopping, as import does.
    @Test func stopShowsTheExportStoppingUntilItEnds() throws {
        // Arrange
        var run = try Self.exporting(["Harbor Road", "Night Drive"])
        run.count(made: 3, of: 8)

        // Act
        run.stop()

        // Assert
        #expect(
            run.mode
                == .stopping(
                    .init(song: "Harbor Road", songNumber: 1, songCount: 2, done: 3, total: 8)))
    }

    @Test func aStoppingExportGoesOnShowingItsLastMixAndEnds() throws {
        // Arrange
        var report = ExportReport()
        report.add(filesMade: 4)
        report.stop()
        var run = try Self.stopping()

        // Act: the mix in hand made, then the end
        run.count(made: 4, of: 8)
        let counted = run.mode
        run.reach("Night Drive", number: 2)
        let reached = run.mode
        run.end(with: report, folder: Self.folder)

        // Assert: still stopping, on the same song, until it ends
        #expect(counted == .stopping(.init(song: "Harbor Road", done: 4, total: 8)))
        #expect(reached == counted)
        #expect(run.mode == .finished(report, folder: Self.folder))
    }

    @Test func stopOffAnExportChangesNothing() throws {
        // Arrange
        let runs = [ExportRun(), Self.choosing(), try Self.stopping(), try Self.finished()]

        // Act
        let stopped = runs.map { run in
            var stopped = run
            stopped.stop()
            return stopped
        }

        // Assert
        #expect(stopped == runs)
    }
}
