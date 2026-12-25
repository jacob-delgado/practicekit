import Foundation
import Library
import Pipeline
import Testing

/// Quit meeting the Export Practice Mixes sheet: on its choices or an end,
/// Quit puts it away, and Quit cancelled, as a question it asks is
/// answered to stay, brings it back as it was, the end's report and
/// Export Again kept. Closed by its own buttons, it stays closed.
struct ExportRunQuitTests {
    private static let folder = URL(filePath: "/Library/Harbor Road/mixes")

    /// The sheet open on what an export Stop ended came to, offering
    /// Export Again.
    private static func stopped() throws -> ExportRun {
        var run = ExportRun()
        run.open()
        try run.start(songs: ["Harbor Road"])
        var report = ExportReport()
        report.stop()
        run.end(with: report, mixes: .inFolder(folder))
        return run
    }

    @Test func quitPuttingAnEndAwayKeepsItToBringBack() throws {
        // Arrange
        var run = try Self.stopped()
        let end = run.mode
        try run.putAway()
        try #require(!run.isOpen)

        // Act: Quit cancelled
        run.bringBack()

        // Assert: as it was
        #expect(run.isOpen)
        #expect(run.mode == end)
        #expect(run.offersExportAgain)
    }

    /// Opened again while Quit had it put away, as by ⌘E, it shows the
    /// end as Quit left it, not the choices, which would lose it.
    @Test func openingASheetQuitPutAwayShowsItAsItWas() throws {
        // Arrange
        var run = try Self.stopped()
        let end = run.mode
        try run.putAway()

        // Act
        run.open()

        // Assert
        #expect(run.isOpen)
        #expect(run.mode == end)
        #expect(run.offersExportAgain)
    }

    @Test func quitPuttingTheChoicesAwayBringsThemBack() throws {
        // Arrange
        var run = ExportRun()
        run.open()
        try run.putAway()

        // Act
        run.bringBack()

        // Assert
        #expect(run.isOpen)
        #expect(run.mode == .choosing)
    }

    /// Done closed it, so a Quit cancelled later leaves it closed, and
    /// opening it again starts afresh, on the choices.
    @Test func aSheetItsButtonsClosedStaysClosed() throws {
        // Arrange
        var run = try Self.stopped()
        try run.close()

        // Act: Quit cancelled, then the sheet opened
        run.bringBack()
        let closedStill = !run.isOpen
        run.open()

        // Assert
        #expect(closedStill)
        #expect(run.mode == .choosing)
    }

    /// While an export runs, the sheet refuses Quit, so Quit never puts
    /// it away; asked to, it refuses as closing does.
    @Test func quitCantPutAwayAnExportRunning() throws {
        // Arrange
        var run = ExportRun()
        run.open()
        try run.start(songs: ["Harbor Road"])

        // Act & Assert
        #expect(throws: ExportRun.Refusal.exporting) { try run.putAway() }
        #expect(run.isOpen)
    }
}
