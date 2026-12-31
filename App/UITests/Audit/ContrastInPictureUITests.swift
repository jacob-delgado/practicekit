import XCTest

/// How the audit's filter judges contrast in the window's picture
/// (``WindowPicture``): a text the audit misjudges, off a whole point or
/// on one, and a text, a control or a graphic of the app's own on a
/// material of the system's (the sidebar's are
/// `SidebarContrastUITests`'). The app isn't launched: the picture's
/// pixels are all there is to read.
final class ContrastInPictureUITests: UITestCase {

    /// A text's frame, its top off a whole point, as the step's countdown's
    /// sat where the audit failed it: the picture takes in the whole
    /// pixels a half point touches (`pixels(in:)`), as every text the
    /// audit fails is judged alike, on a whole point or off one.
    private let offAWholePoint = CGRect(x: 105, y: 102.5, width: 10, height: 4)

    /// The step's countdown as the audit failed it at a half point: its
    /// glyphs #DFDFDF on its card's #2B2C2E, 10.5:1.
    func testAReadableTextOffAWholePointIsLeftOut() throws {
        // Arrange
        let countdown = try WindowPicture.dotted(ground: [0x2B2C2E], glyph: 0xDFDFDF)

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
        let faint = try WindowPicture.dotted(ground: [0x1E1E1E], glyph: 0x2F2F2F)

        // Act
        let isMisjudged = XCUIApplication.AuditFilter.isMisjudgedText(
            framed: offAWholePoint, in: faint)

        // Assert
        XCTAssertFalse(isMisjudged, "a faint text off a whole point is kept")
    }

    /// A text's frame on a whole point, as the session's clock's sat
    /// where the audit failed it.
    private let onAWholePoint = CGRect(x: 105, y: 102, width: 10, height: 4)

    /// The mixer's footer, on the inspector's material, as the audit
    /// failed it, though drawn at 12.5:1: its glyphs on a dithered ground.
    func testAReadableTextOnAMaterialIsLeftOut() throws {
        // Arrange
        let footer = try WindowPicture.dotted(ground: [0xECECEC, 0xEBECEC], glyph: 0x262626)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isMisjudgedText(
            framed: onAWholePoint, in: footer)

        // Assert
        XCTAssertTrue(isLeftOut, "a readable text on a material is left out")
    }

    /// A caption in the secondary gray on the inspector's material, 2.4:1,
    /// as one added to the mixer would be: measured, and kept.
    func testAFaintTextOnAMaterialIsKept() throws {
        // Arrange
        let caption = try WindowPicture.dotted(ground: [0xECECEC, 0xEBECEC], glyph: 0x9A9A9A)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isMisjudgedText(
            framed: onAWholePoint, in: caption)

        // Assert
        XCTAssertFalse(isLeftOut, "a faint text on a material is kept")
    }

    /// The system's accent blue, as an icon or a slider's track draws it.
    private let accentBlue: UInt32 = 0x007AFF

    /// A popover's heading beside its icon in the accent blue, more
    /// pixels than the heading's: the picture can't tell which is the
    /// text, so the heading is kept, as nothing shows it reads well.
    func testATextOnAMaterialBesideAnIconIsKept() throws {
        // Arrange
        let heading = try WindowPicture.text(0x262626, beside: accentBlue, at: onAWholePoint)

        // Act
        let contrast = heading.contrast(of: onAWholePoint)
        let isLeftOut = XCUIApplication.AuditFilter.isMisjudgedText(
            framed: onAWholePoint, in: heading)

        // Assert
        XCTAssertNil(contrast, "the picture can't measure it")
        XCTAssertFalse(isLeftOut, "a text the picture can't measure is kept")
    }

    /// A borderless button's label in the secondary gray, 2.4:1, on the
    /// inspector's material: measured, and kept.
    func testAFaintControlOnAMaterialIsKept() throws {
        // Arrange
        let button = try WindowPicture.dotted(ground: [0xECECEC, 0xEBECEC], glyph: 0x9A9A9A)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isControlLeftOutOnMaterial(
            framed: onAWholePoint, in: button)

        // Assert
        XCTAssertFalse(isLeftOut, "a faint control on a material is kept")
    }

    /// A borderless button's label in the primary color, 12.5:1: left out.
    func testAReadableControlOnAMaterialIsLeftOut() throws {
        // Arrange
        let button = try WindowPicture.dotted(ground: [0xECECEC, 0xEBECEC], glyph: 0x262626)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isControlLeftOutOnMaterial(
            framed: onAWholePoint, in: button)

        // Assert
        XCTAssertTrue(isLeftOut, "a readable control on a material is left out")
    }

    /// A control the picture can't measure, its label beside a bezel or a
    /// knob of more pixels: nothing shows it reads well, so kept.
    func testAControlOnAMaterialThePictureCantMeasureIsKept() throws {
        // Arrange
        let slider = try WindowPicture.text(0x262626, beside: accentBlue, at: onAWholePoint)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isControlLeftOutOnMaterial(
            framed: onAWholePoint, in: slider)

        // Assert
        XCTAssertFalse(isLeftOut, "a control the picture can't measure is kept")
    }

    /// A graphic the picture can't measure, a symbol beside a mark of
    /// another color of more pixels: kept, as a control is.
    func testAGraphicOnAMaterialThePictureCantMeasureIsKept() throws {
        // Arrange
        let symbol = try WindowPicture.text(0x262626, beside: accentBlue, at: onAWholePoint)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isGraphicLeftOutOnMaterial(
            framed: onAWholePoint, in: symbol)

        // Assert
        XCTAssertFalse(isLeftOut, "a graphic the picture can't measure is kept")
    }

    /// A symbol in a gray at 3.3:1 on the inspector's material: left out,
    /// as WCAG asks 3:1 of a graphic, where a control's label, text, drawn
    /// the same is kept.
    func testAGraphicAtThreeToOneOnAMaterialIsLeftOut() throws {
        // Arrange
        let symbol = try WindowPicture.dotted(ground: [0xECECEC, 0xEBECEC], glyph: 0x808080)

        // Act
        let isGraphicLeftOut = XCUIApplication.AuditFilter.isGraphicLeftOutOnMaterial(
            framed: onAWholePoint, in: symbol)
        let isControlLeftOut = XCUIApplication.AuditFilter.isControlLeftOutOnMaterial(
            framed: onAWholePoint, in: symbol)

        // Assert
        XCTAssertTrue(isGraphicLeftOut, "a graphic at 3.3:1 is left out")
        XCTAssertFalse(isControlLeftOut, "a control's label at 3.3:1 is kept")
    }

    /// A symbol in the secondary gray, 2.4:1, on the inspector's
    /// material: kept.
    func testAFaintGraphicOnAMaterialIsKept() throws {
        // Arrange
        let symbol = try WindowPicture.dotted(ground: [0xECECEC, 0xEBECEC], glyph: 0x9A9A9A)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isGraphicLeftOutOnMaterial(
            framed: onAWholePoint, in: symbol)

        // Assert
        XCTAssertFalse(isLeftOut, "a faint graphic on a material is kept")
    }

    /// The session's clock as the audit failed it on a whole point in
    /// Light Mode: its glyphs #272727 on white, 14.9:1.
    func testAReadableTextOnAWholePointIsLeftOut() throws {
        // Arrange
        let clock = try WindowPicture.dotted(ground: [0xFFFFFF], glyph: 0x272727)

        // Act
        let isMisjudged = XCUIApplication.AuditFilter.isMisjudgedText(
            framed: onAWholePoint, in: clock)

        // Assert
        XCTAssertTrue(isMisjudged, "a readable text on a whole point is left out")
    }

    /// A faint clock in the same place, #808080 on white, 3.9:1: still a
    /// failure.
    func testAFaintTextOnAWholePointIsKept() throws {
        // Arrange
        let clock = try WindowPicture.dotted(ground: [0xFFFFFF], glyph: 0x808080)

        // Act
        let contrast = clock.contrast(of: onAWholePoint)
        let isMisjudged = XCUIApplication.AuditFilter.isMisjudgedText(
            framed: onAWholePoint, in: clock)

        // Assert
        XCTAssertEqual(contrast ?? 0, 3.95, accuracy: 0.01, "the glyphs against their ground")
        XCTAssertFalse(isMisjudged, "a faint text on a whole point is kept")
    }

    func testATextPastThePictureIsLeftToTheAudit() throws {
        // Arrange
        let countdown = try WindowPicture.dotted(ground: [0x2B2C2E], glyph: 0xDFDFDF)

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
        let titleBar = try WindowPicture.dotted(ground: [0x28282A, 0x27282A], glyph: 0xA3A4A6)

        // Act
        let contrast = titleBar.contrast(of: offAWholePoint)

        // Assert
        XCTAssertEqual(contrast ?? 0, 5.9, accuracy: 0.05, "the glyphs against their ground")
    }

    /// A faint name, #C0C0C0, 1.8:1, beside `square`, off a whole point.
    private func faintText(beside square: UInt32) throws -> WindowPicture {
        try WindowPicture.text(0xC0C0C0, beside: square, at: offAWholePoint)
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

    /// A text's frame in a window 20 points square: pixels 4 to 35
    /// across, 8 to 27 down.
    private let wideFrame = CGRect(x: 102, y: 104, width: 16, height: 10)

    /// A text in a gray, #8A8A8A, on a dark chip, #3A3A3A, at 3.3:1, the
    /// frame's white around the chip: every pixel of the text lies between
    /// the white and the chip, as an edge of the chip's would, but none
    /// touches the white, so it is a mark of its own on the chip, not the
    /// chip's edge. The frame draws two marks, no one text's, and the text
    /// is kept, not left out as the chip, 11.4:1 against the window.
    func testATextOnAChipInsideItsFrameIsKept() throws {
        // Arrange
        let picture = try WindowPicture.text(0x8A8A8A, onAChip: 0x3A3A3A)

        // Act
        let isMisjudged = XCUIApplication.AuditFilter.isMisjudgedText(
            framed: wideFrame, in: picture)

        // Assert
        XCTAssertFalse(isMisjudged, "a faint text on a chip is kept")
    }

    /// Graphite's Journal row in Dark Mode: an icon in a gray that lies
    /// between the sidebar and white, #8C8D8E, seven pixels wide and
    /// sixteen tall, then more pixels of words in white, shorter. The
    /// icon's pixels by the ground are white's edges and drawn solid, a
    /// mark of its own; those further in are that mark's too, not a
    /// second mark of the same gray, which, drawn on the first, was
    /// measured against it at 1:1.
    /// So the icon, at 4.4:1, is the row's, and the row is left out: the
    /// audit failed it in Tab and Modes, where it reads well (2026-12-30).
    func testAGrayIconWiderThanItsEdgesIsOneMark() throws {
        // Arrange
        let frame = CGRect(x: 102, y: 104, width: 16, height: 10)
        let label = LabelWidths(whole: 8, firstWord: 4)
        let row = try WindowPicture.drawn(
            (0..<1_600).map { index in
                let (row, column) = index.quotientAndRemainder(dividingBy: 40)
                if (10...25).contains(row), (6...12).contains(column) { return 0x8C8D8E }
                if (12...23).contains(row), (18...34).contains(column), column % 2 == 0 {
                    return 0xFFFFFF
                }
                return WindowPicture.darkSidebar[(row + column) % 2]
            },
            width: 40)

        // Act
        let marks = row.drawing(in: frame)?.marks
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: frame, labeled: label, in: row)

        // Assert
        XCTAssertEqual(marks?.count, 2, "the icon and the words: \(row.reading(of: frame))")
        XCTAssertTrue(isLeftOut, "a row whose gray icon and white words read well is left out")
    }

    /// Graphite's row in Dark Mode with a faint count after its name: an
    /// icon, #808486, 3.9:1, and the count, #4A4E50, 1.8:1, each drawn
    /// solid in a mix of the sidebar and the name's white. Each is a mark
    /// of its own, so the count is measured, and the row kept. Only the
    /// commonest such run, the icon's, was a mark, and the count, taken
    /// for the name's edges, was left out with the row.
    func testEveryFainterRunOfTheNamesHueIsAMark() throws {
        // Arrange
        let frame = CGRect(x: 102, y: 104, width: 26, height: 12)
        let label = LabelWidths(whole: 12, firstWord: 4)
        let row = try WindowPicture.drawn(
            (0..<2_400).map { index in
                let (row, column) = index.quotientAndRemainder(dividingBy: 60)
                let ground = WindowPicture.darkSidebar[(row + column) % 2]
                guard (12...25).contains(row) else { return ground }
                if (6...13).contains(column) { return 0x808486 }
                if (14...23).contains(row), (20...41).contains(column), column % 4 < 2 {
                    return 0xFFFFFF
                }
                if (16...23).contains(row), [46, 47, 50, 51].contains(column) { return 0x4A4E50 }
                return ground
            },
            width: 60)

        // Act
        let marks = row.drawing(in: frame)?.marks
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: frame, labeled: label, in: row)

        // Assert
        XCTAssertEqual(
            marks?.count, 3, "the icon, the name and the count: \(row.reading(of: frame))")
        XCTAssertFalse(isLeftOut, "a row with a faint count is kept")
    }

    /// Black text and, after it, four pixels of a pale yellow, 1.3:1, a
    /// faint dot of another hue, too few to count as a mark: no mix of the
    /// text's colors explains it, so the frame isn't one text's, and the
    /// text is kept.
    func testAFaintDotOfAnotherHueIsKept() throws {
        // Arrange
        let picture = try WindowPicture.drawn(
            (0..<1_600).map { index in
                let (row, column) = index.quotientAndRemainder(dividingBy: 40)
                if (10...25).contains(row), (4...28).contains(column), column % 2 == 0 {
                    return 0x262626
                }
                if (16...17).contains(row), (31...32).contains(column) { return 0xF5E08A }
                return 0xFFFFFF
            },
            width: 40)

        // Act
        let isMisjudged = XCUIApplication.AuditFilter.isMisjudgedText(
            framed: wideFrame, in: picture)

        // Assert
        XCTAssertFalse(isMisjudged, "a text with a faint dot of another hue is kept")
    }

    /// A picture of part of the window, 40 pixels across for 25 points,
    /// as a window partly off its display could be pictured: no whole
    /// scale reads it, so none is read, and the audit stops, as every
    /// frame would be measured in another's pixels.
    func testAPictureOfPartOfTheWindowReadsNoScale() throws {
        // Arrange
        let window = CGRect(x: 100, y: 100, width: 25, height: 10)

        // Act
        let picture = try WindowPicture.drawn(
            [UInt32](repeating: 0xFFFFFF, count: 800), width: 40, of: window)

        // Assert
        XCTAssertEqual(picture.scale, 0, "a picture of part of the window reads no scale")
    }

    /// A frame of no place, as an element's can be, null or endless: no
    /// pixels hold it, so it isn't measured, and its issue is kept.
    func testAFrameOfNoPlaceIsntMeasured() throws {
        // Arrange
        let picture = try WindowPicture.dotted(ground: [0xFFFFFF], glyph: 0x262626)

        // Act
        let null = picture.contrast(of: .null)
        let endless = picture.contrast(of: .infinite)

        // Assert
        XCTAssertNil(null, "a null frame isn't measured")
        XCTAssertNil(endless, "an endless frame isn't measured")
    }
}
