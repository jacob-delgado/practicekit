import XCTest

/// How the audit's filter tells the label the system draws on the
/// sidebar's selection, white on its highlight, which it leaves out, from
/// a text the app draws there, which it judges as the rest of the
/// sidebar (`AuditFilter.isSelectionLabel(framed:in:sidebar:)`). The app
/// isn't launched: the picture's pixels are all there is to read.
final class SelectionLabelUITests: UITestCase {
    /// A text's frame on a whole point: pixels 10 to 29 across, rows 4 to
    /// 11, of a window at (100, 100) drawn at 2x.
    private let onAWholePoint = CGRect(x: 105, y: 102, width: 10, height: 4)

    /// The label of a row in these pictures, as wide as the words drawn,
    /// two and a half points, its first word all of it.
    private let rowsWords = LabelWidths(whole: 2.5, firstWord: 2.5)

    /// The sidebar's material in Dark Mode, as a UI test's window drew
    /// it, a level apart where it dithers.
    private let sidebar: [UInt32] = [0x24282A, 0x25292B]

    /// The window's whole frame, all sidebar in these pictures.
    private let wholeWindow = CGRect(x: 100, y: 100, width: 20, height: 10)

    /// A selected row: `highlight` across `onAWholePoint`'s rows, 4 to
    /// 11, the Dark Mode selection's blue as the sidebar's glass tints it
    /// unless given, its label's strokes in `glyph` at columns 20, 23 and
    /// 26, and the rest of the window `ground`, the sidebar's material in
    /// Dark Mode unless given.
    private func selectedRow(
        _ glyph: UInt32, highlight: UInt32 = 0x5E8CD5, ground: UInt32 = 0x24282A
    ) throws -> WindowPicture {
        let rows = Int((onAWholePoint.minY - 100) * 2)..<Int((onAWholePoint.maxY - 100) * 2)
        return try WindowPicture.drawn(
            (0..<800).map { index in
                let (row, column) = index.quotientAndRemainder(dividingBy: 40)
                guard rows.contains(row) else { return ground }
                return [20, 23, 26].contains(column) ? glyph : highlight
            },
            width: 40)
    }

    /// The label AppKit draws on the selected row, white on the
    /// highlight, 3.4:1: the system's, and left out.
    func testTheSystemsLabelOnTheSelectionIsLeftOut() throws {
        // Arrange
        let row = try selectedRow(0xFFFFFF)

        // Act
        let isLabel = XCUIApplication.AuditFilter.isSelectionLabel(
            framed: onAWholePoint, in: row, sidebar: wholeWindow)

        // Assert
        XCTAssertTrue(isLabel, "white on the highlight is the system's label")
    }

    /// The system's label on the selection where the sidebar's frame
    /// runs past the window, as its outline's does, under the bar or
    /// past the last row: the sidebar's ground is read from what the
    /// window draws of it, and the label is still the system's.
    func testTheSystemsLabelIsLeftOutWhereTheSidebarRunsPastTheWindow() throws {
        // Arrange
        let row = try selectedRow(0xFFFFFF)
        let pastTheWindow = CGRect(x: 100, y: 96, width: 20, height: 30)

        // Act
        let isLabel = XCUIApplication.AuditFilter.isSelectionLabel(
            framed: onAWholePoint, in: row, sidebar: pastTheWindow)

        // Assert
        XCTAssertTrue(isLabel, "the system's label, though the sidebar runs past the window")
    }

    /// A text the app colors on the selected row, in the label color as
    /// forcing it draws it, #262626 on the highlight, 4.4:1, as a song's
    /// name did (`SongRow`): not the system's label, and kept.
    func testTheAppsDarkTextOnTheSelectionIsKept() throws {
        // Arrange
        let row = try selectedRow(0x262626)

        // Act
        let isLabel = XCUIApplication.AuditFilter.isSelectionLabel(
            framed: onAWholePoint, in: row, sidebar: wholeWindow)
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, labeled: rowsWords, in: row)

        // Assert
        XCTAssertFalse(isLabel, "dark text on the highlight is the app's")
        XCTAssertFalse(isLeftOut, "the app's dark text on the highlight is kept")
    }

    /// A text the app draws in the quaternary gray on the selected row,
    /// white a sixth of the way over the highlight: kept.
    func testTheAppsFaintTextOnTheSelectionIsKept() throws {
        // Arrange
        let row = try selectedRow(0x79A0DC)

        // Act
        let isLabel = XCUIApplication.AuditFilter.isSelectionLabel(
            framed: onAWholePoint, in: row, sidebar: wholeWindow)
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, labeled: rowsWords, in: row)

        // Assert
        XCTAssertFalse(isLabel, "faint text on the highlight is the app's")
        XCTAssertFalse(isLeftOut, "the app's faint text on the highlight is kept")
    }

    /// White on the sidebar's own material, with no highlight under it:
    /// not the selection's label, whatever row it is in.
    func testWhiteOffTheHighlightIsNotTheSelectionsLabel() throws {
        // Arrange
        let row = try selectedRow(0xFFFFFF, highlight: sidebar[0])

        // Act
        let isLabel = XCUIApplication.AuditFilter.isSelectionLabel(
            framed: onAWholePoint, in: row, sidebar: wholeWindow)

        // Assert
        XCTAssertFalse(isLabel, "white on the sidebar's ground isn't on a highlight")
    }

    /// The light sidebar, #ECEDEE.
    private let lightSidebar: UInt32 = 0xECEDEE

    /// The label AppKit draws white on the selection in the yellow accent,
    /// #FFC600, 1.6:1: the system's drawing of the accent the person
    /// chose, left out as any selected row's label is.
    func testTheSystemsLabelOnAYellowSelectionIsLeftOut() throws {
        // Arrange
        let row = try selectedRow(0xFFFFFF, highlight: 0xFFC600, ground: lightSidebar)

        // Act
        let isLabel = XCUIApplication.AuditFilter.isSelectionLabel(
            framed: onAWholePoint, in: row, sidebar: wholeWindow)

        // Assert
        XCTAssertTrue(isLabel, "white on the yellow highlight is the system's label")
    }

    /// The same in the graphite accent, #989898, 2.9:1.
    func testTheSystemsLabelOnAGraphiteSelectionIsLeftOut() throws {
        // Arrange
        let row = try selectedRow(0xFFFFFF, highlight: 0x989898, ground: lightSidebar)

        // Act
        let isLabel = XCUIApplication.AuditFilter.isSelectionLabel(
            framed: onAWholePoint, in: row, sidebar: wholeWindow)

        // Assert
        XCTAssertTrue(isLabel, "white on the graphite highlight is the system's label")
    }
}
