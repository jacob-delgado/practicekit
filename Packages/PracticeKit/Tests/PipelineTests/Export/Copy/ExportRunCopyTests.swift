import Foundation
import Library
import Pipeline
import Testing

/// A many-song export's end, and the copy of its mixes into one folder:
/// not copied, copying, stopping, or copied, and again.
struct ExportRunCopyTests {
    private static let chosen = URL(filePath: "/Users/someone/Practice Mixes")

    /// The sheet open on its choices.
    private static func choosing() -> ExportRun {
        var run = ExportRun()
        run.open()
        return run
    }

    /// The sheet open on an export of two songs running.
    private static func exporting() throws -> ExportRun {
        var run = choosing()
        try run.start(songs: ["Harbor Road", "Night Drive"])
        return run
    }

    /// The sheet open on an export of `mixes` ended.
    private static func finished(
        _ mixes: ExportRun.Mixes = .ofSongs(.notCopied)
    ) throws
        -> ExportRun
    {
        var run = try exporting()
        run.end(with: ExportReport(), mixes: mixes)
        return run
    }

    /// The sheet closed on a many-song export's end.
    private static func closed() throws -> ExportRun {
        var run = try finished()
        try run.close()
        return run
    }

    /// The sheet open on the export's mixes being copied.
    private static func copying() throws -> ExportRun {
        var run = try finished()
        try run.startCopy()
        return run
    }

    private static func report(copied: Int, of total: Int) -> MixesCopy.Report {
        MixesCopy.Report(into: chosen, copied: copied, of: total)
    }

    @Test func aManySongExportsMixesAreCopiedUntilTheCopyEnds() throws {
        // Arrange
        var run = try Self.finished()
        let progress = MixesCopy.Progress(song: "Night Drive", copied: 9, total: 16)
        let report = Self.report(copied: 16, of: 16)

        // Act: begun
        try run.startCopy()

        // Assert: copying, nothing copied yet
        #expect(run.mode == .finished(ExportReport(), mixes: .ofSongs(.copying(.init()))))

        // Act: counted
        run.countCopy(progress)

        // Assert: copying, as far as it got
        #expect(run.mode == .finished(ExportReport(), mixes: .ofSongs(.copying(progress))))

        // Act: ended
        run.endCopy(with: report)

        // Assert: copied, the export's end still shown
        #expect(run.mode == .finished(ExportReport(), mixes: .ofSongs(.copied(report))))
    }

    @Test func mixesCopiedCanBeCopiedAgainElsewhere() throws {
        // Arrange
        var run = try Self.copying()
        run.endCopy(with: Self.report(copied: 16, of: 16))

        // Act
        try run.startCopy()

        // Assert
        #expect(run.mode == .finished(ExportReport(), mixes: .ofSongs(.copying(.init()))))
    }

    /// One song's export shows its folder, and one that showed none has
    /// none; nor is there a copy before the export ends, after its sheet
    /// closed, or a second while one runs.
    @Test func aCopyIsRefusedWithNothingToCopyOrOneRunning() throws {
        // Arrange
        let runs = [
            Self.choosing(), try Self.exporting(), try Self.finished(.inFolder(Self.chosen)),
            try Self.finished(.none), try Self.closed(),
        ]
        var copying = try Self.copying()

        // Act & Assert
        for run in runs {
            var run = run
            #expect(throws: ExportRun.Refusal.nothingToCopy) { try run.startCopy() }
        }
        #expect(throws: ExportRun.Refusal.copying) { try copying.startCopy() }
    }

    /// Stop ends a copy once the mix in hand is copied: meanwhile the
    /// sheet says it is stopping, as an export's does.
    @Test func stopShowsTheCopyStoppingUntilItEnds() throws {
        // Arrange
        var run = try Self.copying()
        let progress = MixesCopy.Progress(song: "Night Drive", copied: 9, total: 16)
        run.countCopy(progress)
        let report = Self.report(copied: 10, of: 16)

        // Act: stopped
        try run.stop()

        // Assert: stopping where it was
        #expect(run.mode == .finished(ExportReport(), mixes: .ofSongs(.stopping(progress))))

        // Act: the mix in hand copied, then the end
        run.countCopy(MixesCopy.Progress(song: "Night Drive", copied: 10, total: 16))
        run.endCopy(with: report)

        // Assert
        #expect(run.mode == .finished(ExportReport(), mixes: .ofSongs(.copied(report))))
    }

    /// The copy's end is said on the sheet, so it stays open while the
    /// copy runs or stops, and opening it again shows the copy.
    @Test func theSheetStaysOnACopyRunningOrStopping() throws {
        // Arrange
        var running = try Self.copying()
        var stopping = try Self.copying()
        try stopping.stop()
        let shown = [running.mode, stopping.mode]

        // Act
        running.open()
        stopping.open()

        // Assert
        #expect(throws: ExportRun.Refusal.copying) { try running.close() }
        #expect(throws: ExportRun.Refusal.copying) { try stopping.close() }
        #expect([running.mode, stopping.mode] == shown)
        #expect(running.isOpen && stopping.isOpen)
    }

    @Test func copyProgressOffACopyChangesNothing() throws {
        // Arrange
        var copied = try Self.copying()
        copied.endCopy(with: Self.report(copied: 16, of: 16))
        let runs = [
            Self.choosing(), try Self.finished(), try Self.finished(.inFolder(Self.chosen)), copied,
        ]

        // Act
        let moved = runs.map { run in
            var moved = run
            moved.countCopy(MixesCopy.Progress(song: "Night Drive", copied: 9, total: 16))
            moved.endCopy(with: Self.report(copied: 3, of: 16))
            return moved
        }

        // Assert
        #expect(moved == runs)
    }

    /// A copy makes no mixes in the library, and what it leaves copied
    /// is whole, so choosing another library asks nothing of it.
    @Test func aCopyRunningIsntMakingMixes() throws {
        // Arrange
        var stopping = try Self.copying()
        try stopping.stop()

        // Act
        let making = [try Self.copying(), stopping].map(\.makingMixes)

        // Assert
        #expect(making == [nil, nil])
    }
}
