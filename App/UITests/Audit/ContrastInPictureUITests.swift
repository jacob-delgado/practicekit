import XCTest

/// How the audit's filter judges contrast in the window's picture
/// (``WindowPicture``): a text the audit misjudges, off a whole point, and
/// a text, a control or a graphic of the app's own on a material of the
/// system's, the sidebar's among them. The app isn't launched: the
/// picture's pixels are all there is to read.
final class ContrastInPictureUITests: UITestCase {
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

    /// A text's frame on a whole point, where the audit's verdict would
    /// stand but for the material under it.
    private let onAWholePoint = CGRect(x: 105, y: 102, width: 10, height: 4)

    /// The mixer's footer, on the inspector's material, as the audit
    /// failed it, though drawn at 12.5:1: its glyphs on a dithered ground.
    func testAReadableTextOnAMaterialIsLeftOut() throws {
        // Arrange
        let footer = try picture(ground: [0xECECEC, 0xEBECEC], glyph: 0x262626)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutOnMaterial(
            framed: onAWholePoint, in: footer)

        // Assert
        XCTAssertTrue(isLeftOut, "a readable text on a material is left out")
    }

    /// A caption in the secondary gray on the inspector's material, 2.4:1,
    /// as one added to the mixer would be: measured, and kept.
    func testAFaintTextOnAMaterialIsKept() throws {
        // Arrange
        let caption = try picture(ground: [0xECECEC, 0xEBECEC], glyph: 0x9A9A9A)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutOnMaterial(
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
        let heading = try text(0x262626, beside: accentBlue, at: onAWholePoint)

        // Act
        let contrast = heading.contrast(of: onAWholePoint)
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutOnMaterial(
            framed: onAWholePoint, in: heading)

        // Assert
        XCTAssertNil(contrast, "the picture can't measure it")
        XCTAssertFalse(isLeftOut, "a text the picture can't measure is kept")
    }

    /// A borderless button's label in the secondary gray, 2.4:1, on the
    /// inspector's material: measured, and kept.
    func testAFaintControlOnAMaterialIsKept() throws {
        // Arrange
        let button = try picture(ground: [0xECECEC, 0xEBECEC], glyph: 0x9A9A9A)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isControlLeftOutOnMaterial(
            framed: onAWholePoint, in: button)

        // Assert
        XCTAssertFalse(isLeftOut, "a faint control on a material is kept")
    }

    /// A borderless button's label in the primary color, 12.5:1: left out.
    func testAReadableControlOnAMaterialIsLeftOut() throws {
        // Arrange
        let button = try picture(ground: [0xECECEC, 0xEBECEC], glyph: 0x262626)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isControlLeftOutOnMaterial(
            framed: onAWholePoint, in: button)

        // Assert
        XCTAssertTrue(isLeftOut, "a readable control on a material is left out")
    }

    /// A control the picture can't measure, its label beside a bezel or a
    /// knob of more pixels: left to its preview's renders.
    func testAControlOnAMaterialThePictureCantMeasureIsLeftOut() throws {
        // Arrange
        let slider = try text(0x262626, beside: accentBlue, at: onAWholePoint)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isControlLeftOutOnMaterial(
            framed: onAWholePoint, in: slider)

        // Assert
        XCTAssertTrue(isLeftOut, "a control the picture can't measure is left out")
    }

    /// A symbol in a gray at 3.3:1 on the inspector's material: left out,
    /// as WCAG asks 3:1 of a graphic, where a control's label, text, drawn
    /// the same is kept.
    func testAGraphicAtThreeToOneOnAMaterialIsLeftOut() throws {
        // Arrange
        let symbol = try picture(ground: [0xECECEC, 0xEBECEC], glyph: 0x808080)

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
        let symbol = try picture(ground: [0xECECEC, 0xEBECEC], glyph: 0x9A9A9A)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isGraphicLeftOutOnMaterial(
            framed: onAWholePoint, in: symbol)

        // Assert
        XCTAssertFalse(isLeftOut, "a faint graphic on a material is kept")
    }

    /// The sidebar's material in Dark Mode, as a UI test's window drew
    /// it, a level apart where it dithers.
    private let sidebar: [UInt32] = [0x24282A, 0x25292B]

    /// The canary's line in the sidebar (`UITestFaintText`), its glyphs
    /// #4A4E50 on the sidebar's #24282A, 1.8:1, as a caption added to the
    /// sidebar in the quaternary gray: measured, and kept.
    func testAFaintTextOnTheSidebarIsKept() throws {
        // Arrange
        let caption = try picture(ground: sidebar, glyph: 0x4A4E50)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, in: caption)

        // Assert
        XCTAssertFalse(isLeftOut, "a faint text on the sidebar is kept")
    }

    /// A row's name in the sidebar, in the label color, white on its
    /// #24282A, 14.9:1, and 14.7:1 on the dither's lighter level, which
    /// the picture takes for the ground where they tie: left out.
    func testAReadableTextOnTheSidebarIsLeftOut() throws {
        // Arrange
        let name = try picture(ground: sidebar, glyph: 0xFFFFFF)

        // Act
        let contrast = name.contrast(of: onAWholePoint)
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, in: name)

        // Assert
        XCTAssertEqual(contrast ?? 0, 14.7, accuracy: 0.05, "the glyphs against their ground")
        XCTAssertTrue(isLeftOut, "a readable text on the sidebar is left out")
    }

    /// A row's name in the sidebar, white, its icon in the accent blue
    /// in its frame five points before it, as the sidebar's rows hold
    /// theirs: measured past the icon, and left out.
    func testARowsNamePastItsIconOnTheSidebarIsLeftOut() throws {
        // Arrange
        let row = try sidebarRow(0xFFFFFF, icon: accentBlue)

        // Act
        let whole = row.contrast(of: onAWholePoint)
        let words = row.contrast(ofWordsAfterIconIn: onAWholePoint)
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, in: row)

        // Assert
        XCTAssertNil(whole, "the frame whole, icon and name, can't be measured")
        XCTAssertEqual(words ?? 0, 14.9, accuracy: 0.05, "the name against the sidebar")
        XCTAssertTrue(isLeftOut, "a row's readable name past its icon is left out")
    }

    /// A row's name in the quaternary gray, 1.8:1, past its icon: kept.
    func testARowsFaintNamePastItsIconOnTheSidebarIsKept() throws {
        // Arrange
        let row = try sidebarRow(0x4A4E50, icon: accentBlue)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, in: row)

        // Assert
        XCTAssertFalse(isLeftOut, "a row's faint name past its icon is kept")
    }

    /// A song's name in the sidebar beside its cover, a square of more
    /// pixels than the name's, a point and a half from it, closer than any
    /// row's icon: the picture can't tell which is the text, so the name
    /// is kept, as nothing shows it reads well.
    func testATextOnTheSidebarBesideACoverIsKept() throws {
        // Arrange
        let name = try text(0xFFFFFF, beside: 0x5A1E1E, at: onAWholePoint, on: sidebar[0])

        // Act
        let contrast = name.contrast(of: onAWholePoint)
        let words = name.contrast(ofWordsAfterIconIn: onAWholePoint)
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, in: name)

        // Assert
        XCTAssertNil(contrast, "the picture can't measure it")
        XCTAssertNil(words, "nor its words past the cover, with no gap between")
        XCTAssertFalse(isLeftOut, "a text on the sidebar the picture can't measure is kept")
    }

    /// A borderless button's label in the sidebar in the quaternary gray,
    /// 1.8:1: measured, and kept, its label being text.
    func testAFaintControlOnTheSidebarIsKept() throws {
        // Arrange
        let button = try picture(ground: sidebar, glyph: 0x4A4E50)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isControlLeftOutOnMaterial(
            framed: onAWholePoint, in: button)

        // Assert
        XCTAssertFalse(isLeftOut, "a faint control on the sidebar is kept")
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

    /// A window of `ground`, white unless given, and in the text's `frame`
    /// (`offAWholePoint`, pixels 10 to 29 across and 5 to 12 down;
    /// `onAWholePoint`, rows 4 to 11) a square of `square` in its first
    /// seven columns, more pixels than the text's, as a cover or an icon
    /// beside a name draws one, and the text's strokes in `glyph` every
    /// third column from the twentieth.
    private func text(
        _ glyph: UInt32, beside square: UInt32, at frame: CGRect, on ground: UInt32 = 0xFFFFFF
    ) throws
        -> WindowPicture
    {
        let rows = Int((frame.minY - 100) * 2)..<Int((frame.maxY - 100) * 2)
        return try picture(
            (0..<800).map { index in
                let (row, column) = index.quotientAndRemainder(dividingBy: 40)
                guard rows.contains(row) else { return ground }
                if (10..<17).contains(column) { return square }
                if (20..<30).contains(column), column % 3 == 2 { return glyph }
                return ground
            },
            width: 40)
    }

    /// A sidebar row's text in `onAWholePoint` (pixels 10 to 29 across,
    /// rows 4 to 11) on the sidebar's #24282A: its icon in `icon` in the
    /// first four columns, then ten columns, five points, of the sidebar,
    /// as the sidebar's rows leave 6.5 to 10.5 between, then its words'
    /// strokes in `glyph` in columns 24 and 28.
    private func sidebarRow(_ glyph: UInt32, icon: UInt32) throws -> WindowPicture {
        let rows = Int((onAWholePoint.minY - 100) * 2)..<Int((onAWholePoint.maxY - 100) * 2)
        return try picture(
            (0..<800).map { index in
                let (row, column) = index.quotientAndRemainder(dividingBy: 40)
                guard rows.contains(row) else { return sidebar[0] }
                if (10..<14).contains(column) { return icon }
                if column == 24 || column == 28 { return glyph }
                return sidebar[0]
            },
            width: 40)
    }

    /// A faint name, #C0C0C0, 1.8:1, beside `square`, off a whole point.
    private func faintText(beside square: UInt32) throws -> WindowPicture {
        try text(0xC0C0C0, beside: square, at: offAWholePoint)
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
}
