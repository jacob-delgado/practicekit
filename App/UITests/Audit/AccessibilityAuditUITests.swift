import XCTest

/// How the audit reads the element an issue names from XCTest's description
/// of it, which settles most issues without looking the element up, and
/// which display a window is measured on (how a text's contrast is judged
/// in the window's picture is `ContrastInPictureUITests`'). The app isn't
/// launched for those: the description and the displays' frames are all
/// there is to read. And that the audit measures contrast at all, which
/// takes one launch.
final class AccessibilityAuditUITests: UITestCase {
    /// The canary's lines (`UITestFaintText`), and where each is.
    private static let faintLines = [
        "Text too faint to read": "the faint text",
        "Text too faint to read, in the bar": "the faint text in the bar, outside its display",
        "Text too faint to read, off a whole point": "the faint text off a whole point",
        "Text too faint to read, in the inspector": "the faint text on the inspector's material",
        "Text too faint to read, in the sidebar": "the faint text on the sidebar's material",
        "Text too faint to read, unseen in the sidebar":
            "a text drawn all but unseen on the sidebar's material",
        "Text too faint to read, past an icon": "a sidebar row's faint words past its icon",
        "Text too faint to read, before a count":
            "a faint word before a readable count, one text, in the sidebar",
        "Text too faint to read, on the selection": "the app's faint text on the selected row",
    ]

    /// The audit fails a text too faint to read (`UITestFaintText`):
    /// contrast went unchecked on Retina screens while every audit passed,
    /// as the filter read their scale as 1 (found 2026-12-23). And it
    /// fails one in the bottom bar, outside the bar's display, the one
    /// part of the bar left out of contrast; one whose top is off a whole
    /// point, its frame's half point rounded out to whole pixels in the
    /// picture; one in the mixer, on the inspector's material; and in the
    /// sidebar, on its material, a line of its own, one all but unseen,
    /// which the picture reads as nothing drawn, a row's words past its
    /// icon, a faint word before a readable count in one text, and
    /// the app's own line on the selected song's highlight, each of
    /// which the filter judges by the window's picture. In whatever look
    /// the run asks for (`UITestLook`), Light Mode too.
    @MainActor
    func testAFaintTextFailsTheAudit() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"], showsFaintText: true).launch()
        let sidebar = app.outlines["Songs"]
        sidebar.staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10), "the song open")
        app.buttons["Show Mixer"].click()
        XCTAssertTrue(
            app.staticTexts["Text too faint to read, in the inspector"].appears(within: 5),
            "the faint text in the mixer")
        XCTAssertTrue(
            app.staticTexts["Text too faint to read"].appears(within: 10), "the faint text shown")
        scrollSidebar(
            of: app,
            toShow: sidebar.descendants(matching: .any)[
                "Text too faint to read, before a count"])
        XCTAssertTrue(
            app.groups["PlayerBar"].staticTexts["Text too faint to read, in the bar"].exists,
            "the faint text in the bar")
        let offAPoint = app.staticTexts["Text too faint to read, off a whole point"]
        XCTAssertTrue(offAPoint.exists, "the faint text off a whole point")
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
        for (line, place) in Self.faintLines {
            XCTAssertTrue(failed(line), "the audit fails \(place); it kept \(issues)")
        }
    }

    /// Scrolls the sidebar to its end until `line`, last in it, is in
    /// sight above Settings…, and checks the song open, whose row holds a
    /// line of the canary's too, stays in sight below its top: so the
    /// list has no reason to scroll back to it.
    @MainActor
    private func scrollSidebar(of app: XCUIApplication, toShow line: XCUIElement) {
        let (sidebar, foot) = (app.outlines["Songs"], app.buttons["Settings…"])
        let isInSight = { line.exists && line.frame.maxY <= foot.frame.minY }
        for _ in 0..<4 where !isInSight() {
            sidebar.scroll(byDeltaX: 0, deltaY: -2_000)
        }
        XCTAssertTrue(isInSight(), "\(line) in sight, above \(foot)")
        let song = sidebar.staticTexts["Text too faint to read, on the selection"]
        XCTAssertTrue(
            song.exists && sidebar.frame.contains(song.frame), "\(song) in sight, in \(sidebar)")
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

    /// A window of the pictures `WindowPicture.dotted` draws, at (100,
    /// 100), 20 by 10 points, holding `children`, and a sidebar's outline
    /// whose frame runs past the window's bottom, as the outline's does
    /// under the bar or past its last row, holding `inOutline`.
    @MainActor
    private func window(
        holding children: [any XCUIElementSnapshot],
        outlineHolding inOutline: [any XCUIElementSnapshot] = []
    ) -> ElementSnapshotDouble {
        let outline = ElementSnapshotDouble(
            .outline, label: "Songs", frame: CGRect(x: 100, y: 100, width: 20, height: 30),
            children: inOutline)
        return ElementSnapshotDouble(
            .window, frame: CGRect(x: 100, y: 100, width: 20, height: 10),
            children: [outline] + children)
    }

    /// A symbol drawn at 3.3:1, #787878 on the sidebar's material, and
    /// the filter of the window `placing` puts it in.
    @MainActor
    private func symbolAtThreeToOne(
        placedBy placing: (ElementSnapshotDouble) -> ElementSnapshotDouble
    ) throws -> (XCUIApplication.AuditFilter, ElementSnapshotDouble) {
        let symbol = ElementSnapshotDouble(
            .image, label: "Symbol", frame: CGRect(x: 105, y: 102, width: 10, height: 4))
        let picture = try WindowPicture.dotted(ground: WindowPicture.darkSidebar, glyph: 0x787878)
        let filter = XCUIApplication.AuditFilter(
            windows: [placing(symbol)], lowResolution: false, picture: picture)
        return (filter, symbol)
    }

    /// A symbol at 3.3:1 in the sidebar's outline: a graphic there is held
    /// to 3:1, so left out.
    @MainActor
    func testASymbolInTheSidebarsOutlineIsJudgedAsTheSidebars() throws {
        // Arrange
        let (filter, symbol) = try symbolAtThreeToOne { window(holding: [], outlineHolding: [$0]) }

        // Act
        let isLeftOut = filter.leavesOutContrast(on: symbol)

        // Assert
        XCTAssertTrue(isLeftOut, "a symbol at 3.3:1 in the sidebar is left out")
    }

    /// The same symbol inside the outline's frame, which runs past the
    /// window, but not in the outline: in the bottom bar under the
    /// sidebar's column, or the title bar over it. It is the window's,
    /// judged as any graphic there, and kept.
    @MainActor
    func testASymbolInTheSidebarsFrameButNotItsOutlineIsntTheSidebars() throws {
        // Arrange
        let (filter, symbol) = try symbolAtThreeToOne { window(holding: [$0]) }

        // Act
        let isLeftOut = filter.leavesOutContrast(on: symbol)

        // Assert
        XCTAssertFalse(isLeftOut, "a symbol outside the outline isn't judged as the sidebar's")
    }
}
