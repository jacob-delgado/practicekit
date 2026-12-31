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
        let row = try selectedRow(0xFFFFFF, highlight: WindowPicture.darkSidebar[0])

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

    /// The yellow accent's selection in Dark Mode, #FFC600.
    private let yellowHighlight: UInt32 = 0xFFC600

    /// A window at (100, 100), 40 points by 60, drawn at 2x.
    private let tallWindow = CGRect(x: 100, y: 100, width: 40, height: 60)

    /// A frame across a selected row's label and what follows it: pixels
    /// 4 to 75 across, rows 10 to 29, of `tallWindow`.
    private let acrossTheRow = CGRect(x: 102, y: 105, width: 36, height: 10)

    /// `share` of the way from `ground` to `glyph`, as the Mac blends a
    /// glyph's edge into its ground: in levels raised to the power 1.8,
    /// not in sRGB levels. On a ground as saturated as yellow, its blends
    /// lie up to eight levels off the straight line between the two.
    private func textBlend(_ ground: UInt32, _ glyph: UInt32, _ share: Double) -> UInt32 {
        [16, 8, 0].reduce(UInt32(0)) { color, shift in
            let lifted = [ground, glyph].map { pow(Double($0 >> UInt32(shift) & 0xFF) / 255, 1.8) }
            let level = pow(lifted[0] + share * (lifted[1] - lifted[0]), 1 / 1.8) * 255
            return color | UInt32(level.rounded()) << UInt32(shift)
        }
    }

    /// A row selected on the yellow highlight in Dark Mode, rows 8 to 31
    /// of `tallWindow`, the rest the dark sidebar: its label's strokes in
    /// rows 12 to 27, columns 6 to 39, three pixels wide, `name` of the
    /// way from the highlight to white, each with edges 40 and 70 in 100
    /// of the way to it, blended as the Mac blends text; then, if
    /// `caption` is given, a caption's strokes two pixels wide, white
    /// `caption` of the way over the highlight, in rows 15 to 27, columns
    /// 46 to 73, each with an edge half way to it.
    private func yellowSelectedRow(
        name: Double = 1, caption: Double? = nil
    ) throws
        -> WindowPicture
    {
        let nameColor = textBlend(yellowHighlight, 0xFFFFFF, name)
        let captionColor = caption.map { textBlend(yellowHighlight, 0xFFFFFF, $0) }
        return try WindowPicture.drawn(
            (0..<9_600).map { index in
                let (row, column) = index.quotientAndRemainder(dividingBy: 80)
                guard (8...31).contains(row) else { return WindowPicture.darkSidebar[0] }
                if (12...27).contains(row), (6...39).contains(column) {
                    return [
                        yellowHighlight, textBlend(yellowHighlight, nameColor, 0.4), nameColor,
                        nameColor, nameColor, textBlend(yellowHighlight, nameColor, 0.7),
                    ][column % 6]
                }
                if let captionColor, (15...27).contains(row), (46...73).contains(column) {
                    return [
                        yellowHighlight, captionColor, captionColor,
                        textBlend(yellowHighlight, captionColor, 0.5), yellowHighlight,
                    ][column % 5]
                }
                return yellowHighlight
            },
            width: 80)
    }

    /// The label AppKit draws white on the yellow selection in Dark
    /// Mode, its edges blended as the Mac blends text: the system's, and
    /// left out. Those edges lie up to eight levels off the straight line
    /// from the highlight to white, so they were read as a second mark,
    /// #FFDE99, and the label was kept: Tab and Modes failed in yellow
    /// Dark Mode on "Song Tabbed" and "Theory and Cards" (2026-12-31).
    func testTheSystemsLabelWithTheMacsEdgesOnAYellowSelectionIsLeftOut() throws {
        // Arrange
        let row = try yellowSelectedRow()

        // Act
        let isLabel = XCUIApplication.AuditFilter.isSelectionLabel(
            framed: acrossTheRow, in: row, sidebar: tallWindow)

        // Assert
        XCTAssertTrue(isLabel, "the system's label with its edges: \(reading(row))")
    }

    /// What a failure's report shows of a frame on the selection is what
    /// the selection label's rule reads there: the label alone, its edges
    /// white's. Read straight, the edges are a second mark the rule never
    /// saw, #FFDE99, which sent anyone chasing a kept issue to the wrong
    /// mark.
    func testTheSelectionsReportReadsAsItsRuleDoes() throws {
        // Arrange
        let row = try yellowSelectedRow()

        // Act
        let report = reading(row)

        // Assert
        XCTAssertEqual(report, "on #FFC600: #FFFFFF at 1.58:1", "the label alone")
    }

    /// What `row` draws across it as the selection label's rule reads it.
    private func reading(_ row: WindowPicture) -> String {
        XCUIApplication.AuditFilter.selectionLabelReading(framed: acrossTheRow, in: row)
    }

    /// A text the app draws on the yellow selection in white at 55 in
    /// 100 of the way over the highlight, as the secondary label color
    /// draws: drawn solid, it is a mark of its own, not the label's
    /// edges, whether beside the system's label or the whole of what the
    /// row draws, and it is kept.
    func testAHalfWhiteTextOnAYellowSelectionIsKept() throws {
        // Arrange
        let withCaption = try yellowSelectedRow(caption: 0.55)
        let halfWhiteName = try yellowSelectedRow(name: 0.55)

        // Act
        let isLabelWithCaption = XCUIApplication.AuditFilter.isSelectionLabel(
            framed: acrossTheRow, in: withCaption, sidebar: tallWindow)
        let isHalfWhiteLabel = XCUIApplication.AuditFilter.isSelectionLabel(
            framed: acrossTheRow, in: halfWhiteName, sidebar: tallWindow)

        // Assert
        XCTAssertFalse(
            isLabelWithCaption, "a half-white caption is the app's: \(reading(withCaption))")
        XCTAssertFalse(
            isHalfWhiteLabel, "a half-white name is the app's: \(reading(halfWhiteName))")
    }
}
