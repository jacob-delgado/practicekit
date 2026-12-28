import XCTest

/// How the audit reads the element an issue names from XCTest's description
/// of it, which settles most issues without looking the element up, and
/// which display a window is measured on, and how a text the audit
/// misjudges is measured in the window's picture. The app isn't launched
/// for those: the description, the displays' frames and the picture's
/// pixels are all there is to read. And that the audit measures contrast
/// at all, which takes one launch.
final class AccessibilityAuditUITests: UITestCase {
    /// The audit fails a text too faint to read (`UITestFaintText`):
    /// contrast went unchecked on Retina screens while every audit passed,
    /// as the filter read their scale as 1 (found 2026-12-23). And it
    /// fails one in the bottom bar, outside the bar's display, the one
    /// part of the bar left out of contrast; and one whose top is off a
    /// whole point, which the filter judges by the window's picture.
    @MainActor
    func testAFaintTextFailsTheAudit() throws {
        // Arrange
        let app = FixtureLibrary(songs: [], showsFaintText: true).launch()
        let words = "Text too faint to read"
        let inTheBar = "Text too faint to read, in the bar"
        let offAWholePoint = "Text too faint to read, off a whole point"
        XCTAssertTrue(app.staticTexts[words].appears(within: 10), "the faint text shown")
        XCTAssertTrue(
            app.groups["PlayerBar"].staticTexts[inTheBar].exists, "the faint text in the bar")
        let offAPoint = app.staticTexts[offAWholePoint]
        XCTAssertTrue(offAPoint.exists, "the faint text off a whole point")
        XCTAssertTrue(
            XCUIApplication.AuditFilter.misjudges(offAPoint.frame),
            "its top off a whole point, at \(offAPoint.frame.minY)")
        let display = try app.displayOfFrontWindow()
        try XCTSkipIf(
            display.scale < 2,
            "The window is on \(display): contrast is measured on a Retina display only.")

        // Act
        let kept = try app.contrastIssuesKept()

        // Assert
        // A text's words are its label or its value, as macOS gives either.
        let failed = { (line: String) in
            kept.contains { issue in
                guard let text = issue.element else { return false }
                return text.label == line || text.value as? String == line
            }
        }
        let issues = kept.map(\.compactDescription)
        XCTAssertTrue(failed(words), "the audit fails the faint text; it kept \(issues)")
        XCTAssertTrue(
            failed(inTheBar),
            "the audit fails the faint text in the bar, outside its display; it kept \(issues)")
        XCTAssertTrue(
            failed(offAWholePoint),
            "the audit fails the faint text off a whole point; it kept \(issues)")
    }

    /// A Retina laptop, the main display, with a 1x monitor to its right
    /// and another above it, in AppKit's points.
    private let laptop = WindowDisplay(
        name: "Laptop", frame: CGRect(x: 0, y: 0, width: 1512, height: 982), scale: 2)
    private let beside = WindowDisplay(
        name: "Beside", frame: CGRect(x: 1512, y: 0, width: 1920, height: 1080), scale: 1)
    private let above = WindowDisplay(
        name: "Above", frame: CGRect(x: 0, y: 982, width: 1920, height: 1080), scale: 1)

    func testAWindowIsMeasuredOnTheDisplayItIsOn() {
        // Arrange
        let displays = [laptop, beside, above]

        // Act
        let onLaptop = WindowDisplay.holding(
            CGRect(x: 100, y: 100, width: 800, height: 600), among: displays)
        let onBeside = WindowDisplay.holding(
            CGRect(x: 1700, y: 300, width: 800, height: 600), among: displays)
        let onAbove = WindowDisplay.holding(
            CGRect(x: 100, y: -900, width: 800, height: 600), among: displays)

        // Assert
        XCTAssertEqual(onLaptop, laptop, "the window on the laptop")
        XCTAssertEqual(onBeside, beside, "the window on the monitor beside it")
        XCTAssertEqual(onAbove, above, "the window on the monitor above it, XCTest's y below 0")
    }

    func testAWindowAcrossTwoDisplaysIsMeasuredOnTheOneMostOfItIsOn() {
        // Arrange: three quarters of the window on the monitor beside
        let window = CGRect(x: 1312, y: 100, width: 800, height: 600)

        // Act
        let display = WindowDisplay.holding(window, among: [laptop, beside])

        // Assert
        XCTAssertEqual(display, beside, "the monitor beside, three quarters of the window on it")
    }

    func testAWindowOnNoDisplayHasNoneToBeMeasuredOn() {
        // Act
        let display = WindowDisplay.holding(
            CGRect(x: 5000, y: 100, width: 800, height: 600), among: [laptop, beside])

        // Assert
        XCTAssertNil(display, "no display holds the window")
    }

    /// A window at (100, 100), 20 by 10 points drawn at 2x: every fifth
    /// pixel `glyph`, the rest `ground`, its colors taken in turn, as a
    /// material's dither takes them.
    private func picture(ground: [UInt32], glyph: UInt32) throws -> WindowPicture {
        try picture(
            (0..<800).map { index in index % 5 == 0 ? glyph : ground[index % 5 % ground.count] },
            width: 40)
    }

    /// A window at (100, 100) drawn at 2x, `width` pixels wide, its
    /// pixels `colors`, 0xRRGGBB in sRGB, row by row from the top.
    private func picture(_ colors: [UInt32], width: Int) throws -> WindowPicture {
        var bytes = colors.flatMap { color -> [UInt8] in
            [UInt8(color >> 16 & 0xFF), UInt8(color >> 8 & 0xFF), UInt8(color & 0xFF), 0xFF]
        }
        let height = colors.count / width
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let image = try bytes.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(
                CGContext(
                    data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                    bytesPerRow: width * 4, space: space,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            return try XCTUnwrap(context.makeImage())
        }
        return WindowPicture(
            image: image,
            window: CGRect(x: 100, y: 100, width: Double(width) / 2, height: Double(height) / 2))
    }

    /// A text's frame, its top off a whole point, as the step's countdown's
    /// sat where the audit failed it.
    private let offAWholePoint = CGRect(x: 105, y: 102.5, width: 10, height: 4)

    /// The step's countdown as the audit failed it at a half point: its
    /// glyphs #DFDFDF on its card's #2B2C2E, 10.5:1.
    func testAReadableTextOffAWholePointIsLeftOut() throws {
        // Arrange
        let countdown = try picture(ground: [0x2B2C2E], glyph: 0xDFDFDF)

        // Act
        let contrast = countdown.contrast(of: offAWholePoint)
        let isMisjudged = XCUIApplication.AuditFilter.isMisjudgedText(
            framed: offAWholePoint, in: countdown)

        // Assert
        XCTAssertEqual(contrast ?? 0, 10.49, accuracy: 0.01, "the glyphs against their ground")
        XCTAssertTrue(isMisjudged, "a readable text off a whole point is left out")
    }

    /// A gray too faint to read on a dark window, 1.2:1, as the canary's
    /// (`UITestFaintText`): off a whole point, still a failure.
    func testAFaintTextOffAWholePointIsKept() throws {
        // Arrange
        let faint = try picture(ground: [0x1E1E1E], glyph: 0x2F2F2F)

        // Act
        let isMisjudged = XCUIApplication.AuditFilter.isMisjudgedText(
            framed: offAWholePoint, in: faint)

        // Assert
        XCTAssertFalse(isMisjudged, "a faint text off a whole point is kept")
    }

    func testATextOnAWholePointIsLeftToTheAudit() {
        // Act
        let misjudges = XCUIApplication.AuditFilter.misjudges(
            offAWholePoint.offsetBy(dx: 0, dy: 0.5))

        // Assert
        XCTAssertFalse(misjudges, "on a whole point, the audit's verdict stands")
    }

    func testATextPastThePictureIsLeftToTheAudit() throws {
        // Arrange
        let countdown = try picture(ground: [0x2B2C2E], glyph: 0xDFDFDF)

        // Act
        let contrast = countdown.contrast(of: offAWholePoint.offsetBy(dx: 10, dy: 0))

        // Assert
        XCTAssertNil(contrast, "a text the picture doesn't hold all of isn't measured")
    }

    /// A material dithers its ground over colors a level apart, each of
    /// them showing more than the glyphs: the Settings window's title bar,
    /// its title #A3A4A6, 5.9:1. The ground's colors aren't taken for the
    /// text's.
    func testADitheredGroundIsNotTakenForTheText() throws {
        // Arrange
        let titleBar = try picture(ground: [0x28282A, 0x27282A], glyph: 0xA3A4A6)

        // Act
        let contrast = titleBar.contrast(of: offAWholePoint)

        // Assert
        XCTAssertEqual(contrast ?? 0, 5.9, accuracy: 0.05, "the glyphs against their ground")
    }

    /// A white window, and in the text's frame (`offAWholePoint`, pixels
    /// 10 to 29 across and 5 to 12 down) a square of `square` in its first
    /// seven columns, more pixels than the text's, as a cover or an icon
    /// beside a name draws one, and the text's strokes in a fainter gray,
    /// #C0C0C0, 1.8:1, every third column from the twentieth.
    private func faintText(beside square: UInt32) throws -> WindowPicture {
        try picture(
            (0..<800).map { index in
                let (row, column) = index.quotientAndRemainder(dividingBy: 40)
                guard (5..<13).contains(row) else { return 0xFFFFFF }
                if (10..<17).contains(column) { return square }
                if (20..<30).contains(column), column % 3 == 2 { return 0xC0C0C0 }
                return 0xFFFFFF
            },
            width: 40)
    }

    /// A faint name beside a dark gray square: every pixel of the name is
    /// a mix of the window's white and the square's gray, so only that
    /// its gray is drawn solid tells it from the square's edges.
    func testAFaintTextBesideAMoreNumerousGraySquareIsKept() throws {
        // Arrange
        let picture = try faintText(beside: 0x202020)

        // Act
        let isMisjudged = XCUIApplication.AuditFilter.isMisjudgedText(
            framed: offAWholePoint, in: picture)

        // Assert
        XCTAssertFalse(isMisjudged, "the square's 16:1 isn't the faint text's")
    }

    /// A faint name beside a dark red square, as a song's cover can be.
    func testAFaintTextBesideAMoreNumerousColoredSquareIsKept() throws {
        // Arrange
        let picture = try faintText(beside: 0x5A1E1E)

        // Act
        let isMisjudged = XCUIApplication.AuditFilter.isMisjudgedText(
            framed: offAWholePoint, in: picture)

        // Assert
        XCTAssertFalse(isMisjudged, "the square's 12.8:1 isn't the faint text's")
    }

    /// A main window, 800 by 600 points, its page scrolling under the
    /// bottom bar, 60 points tall: a text on the page above the bar, one
    /// running on under it, and the bar's own; and `sheet`, if any,
    /// over them.
    private func mainWindow(
        sheet: PlacedElement<String>? = nil
    ) -> PlacedElement<String> {
        let page = PlacedElement(
            id: "page", role: .scrollView, frame: CGRect(x: 0, y: 0, width: 800, height: 600),
            children: [
                PlacedElement(
                    id: "above the bar", role: .content,
                    frame: CGRect(x: 20, y: 500, width: 100, height: 16)),
                PlacedElement(
                    id: "under the bar", role: .content,
                    frame: CGRect(x: 20, y: 560, width: 100, height: 16)),
            ])
        let bar = PlacedElement(
            id: "bar", role: .bar, frame: CGRect(x: 0, y: 540, width: 800, height: 60),
            children: [
                PlacedElement(
                    id: "the bar's", role: .content,
                    frame: CGRect(x: 20, y: 560, width: 50, height: 16))
            ])
        return PlacedElement(
            id: "window", role: .window, frame: CGRect(x: 0, y: 0, width: 800, height: 600),
            children: [page, bar] + (sheet.map { [$0] } ?? []))
    }

    func testATextUnderTheBottomBarIsNotDrawnWhole() {
        // Act
        let undrawn = Placement.undrawn(in: [mainWindow()])

        // Assert
        XCTAssertTrue(undrawn.contains("under the bar"), "the page's text under the bar")
        XCTAssertFalse(undrawn.contains("above the bar"), "the page's text above it")
        XCTAssertFalse(undrawn.contains("the bar's"), "the bar's own text")
    }

    /// A tall sheet on a small window runs over the bottom bar's place,
    /// and is drawn over the bar: its text there is drawn whole, and its
    /// contrast checked.
    func testASheetsTextOverTheBottomBarIsDrawnWhole() {
        // Arrange
        let sheet = PlacedElement(
            id: "sheet", role: .sheet, frame: CGRect(x: 100, y: 0, width: 600, height: 590),
            children: [
                PlacedElement(
                    id: "the sheet's", role: .content,
                    frame: CGRect(x: 120, y: 560, width: 100, height: 16))
            ])

        // Act
        let undrawn = Placement.undrawn(in: [mainWindow(sheet: sheet)])

        // Assert
        XCTAssertFalse(undrawn.contains("the sheet's"), "the sheet is drawn over the bar")
        XCTAssertFalse(undrawn.contains("sheet"), "the sheet itself, over the bar")
    }

    /// A popover from a sheet is drawn over the sheet.
    func testASheetsTextUnderAPopoverFromItIsNotDrawnWhole() {
        // Arrange
        let sheet = PlacedElement(
            id: "sheet", role: .sheet, frame: CGRect(x: 100, y: 0, width: 600, height: 500),
            children: [
                PlacedElement(
                    id: "the sheet's", role: .content,
                    frame: CGRect(x: 120, y: 300, width: 100, height: 16)),
                PlacedElement(
                    id: "popover", role: .popUp,
                    frame: CGRect(x: 110, y: 290, width: 200, height: 100)),
            ])

        // Act
        let undrawn = Placement.undrawn(in: [mainWindow(sheet: sheet)])

        // Assert
        XCTAssertTrue(undrawn.contains("the sheet's"), "the popover is drawn over it")
    }

    func testATextUnderAWindowInFrontIsNotDrawnWhole() {
        // Arrange
        let front = PlacedElement(
            id: "front", role: .window, frame: CGRect(x: 0, y: 450, width: 300, height: 100))

        // Act
        let undrawn = Placement.undrawn(in: [front, mainWindow()])

        // Assert
        XCTAssertTrue(undrawn.contains("above the bar"), "the window in front covers it")
        XCTAssertFalse(undrawn.contains("front"), "the window in front, over the bar behind it")
    }

    /// The Settings window's close button, as read on 2026-12-27.
    private let closeButton = CGRect(x: 484, y: 151, width: 16, height: 16)

    /// Settings' title, "General", as the audit failed it, a text of the
    /// window's own level with its close button.
    func testATextLevelWithTheCloseButtonIsTheWindowsTitle() {
        // Act
        let isTitle = WindowTitle.isTitle(
            .staticText, framed: CGRect(x: 729, y: 150, width: 55, height: 16),
            besideClose: closeButton)

        // Assert
        XCTAssertTrue(isTitle, "the title, left out on the title bar's material")
    }

    /// A text of the window's own below the title bar, as a window with no
    /// group around its views has, is the app's.
    func testATextBelowTheTitleBarIsNotTheTitle() {
        // Act
        let isTitle = WindowTitle.isTitle(
            .staticText, framed: CGRect(x: 506, y: 251, width: 45, height: 16),
            besideClose: closeButton)

        // Assert
        XCTAssertFalse(isTitle, "the app's text, whose contrast is checked")
    }

    func testAButtonInTheTitleBarIsNotTheTitle() {
        // Act
        let isTitle = WindowTitle.isTitle(
            .button, framed: CGRect(x: 530, y: 151, width: 16, height: 16),
            besideClose: closeButton)

        // Assert
        XCTAssertFalse(isTitle, "a button, never the title")
    }

    func testAQuotedDescriptionNamesTheTypeAndTheText() throws {
        // Act
        let element = try XCTUnwrap(AuditedElement(describedAs: "\"Song A\" StaticText"))

        // Assert
        XCTAssertEqual(element.type, .staticText)
        XCTAssertEqual(element.text, "Song A")
    }

    func testABareDescriptionNamesTheTypeAlone() throws {
        // Act
        let element = try XCTUnwrap(AuditedElement(describedAs: "Group"))

        // Assert
        XCTAssertEqual(element.type, .group)
        XCTAssertNil(element.text)
    }

    func testAQuoteInTheTextStaysInTheText() throws {
        // Act
        let element = try XCTUnwrap(AuditedElement(describedAs: "\"Say \"hi\"\" Button"))

        // Assert
        XCTAssertEqual(element.type, .button)
        XCTAssertEqual(element.text, "Say \"hi\"")
    }

    /// A menu is outside the windows the audit reads, so an issue on a menu
    /// item matching an ignorable element of a window by its text alone
    /// would be ignored unseen.
    func testAMenuItemIsLeftToBeLookedUp() {
        // Act & Assert
        XCTAssertNil(AuditedElement(describedAs: "\"Song A\" MenuItem"))
    }

    func testAnUnknownTypeIsLeftToBeLookedUp() {
        // Act & Assert
        XCTAssertNil(AuditedElement(describedAs: "\"Song A\" SomethingNew"))
        XCTAssertNil(AuditedElement(describedAs: "\"Song A\""))
    }
}
