import XCTest

/// How the audit's filter reads a frame's ground in the window's picture
/// (``WindowPicture``): a material's dither, each of whose levels heavy
/// figures can outnumber, and a ground that shades across the frame, as
/// a glass popover does. The app isn't launched: the picture's pixels
/// are all there is to read.
final class GroundInPictureUITests: UITestCase {
    /// A text's frame in a window 20 points square: pixels 4 to 35
    /// across, 8 to 27 down.
    private let wideFrame = CGRect(x: 102, y: 104, width: 16, height: 10)

    /// Heavy white figures, two columns in three, which outnumber each
    /// level of the ground's dither though not the two together, and
    /// after them a faint run, #4A4E50, 1.8:1, as " bpm" after a tempo:
    /// the dither is the ground, so the run is measured against it, and
    /// the text kept. The figures' white was taken for the ground.
    func testHeavyFiguresOutnumberingEachLevelOfADitherAreNotTheGround() throws {
        // Arrange
        let tempo = try WindowPicture.drawn(
            (0..<1_600).map { index in
                let (row, column) = index.quotientAndRemainder(dividingBy: 40)
                let ground = WindowPicture.darkSidebar[(row + column) % 2]
                guard (10...25).contains(row) else { return ground }
                if (4...25).contains(column), column % 3 != 2 { return 0xFFFFFF }
                if (29...33).contains(column), (14...21).contains(row), column % 2 == 1 {
                    return 0x4A4E50
                }
                return ground
            },
            width: 40)

        // Act
        let reading = tempo.reading(of: wideFrame)
        let isMisjudged = XCUIApplication.AuditFilter.isMisjudgedText(
            framed: wideFrame, in: tempo)

        // Assert
        XCTAssertFalse(reading.hasPrefix("on #FFFFFF"), "the ground isn't white: \(reading)")
        XCTAssertFalse(isMisjudged, "a faint run after heavy figures is kept")
    }

    /// White rings on a glass popover that darkens a level a row down the
    /// frame, #4E4E4E to #3B3B3B, as the popover's top is lighter than a
    /// line of text further down: the ground shades too gradually for an
    /// edge, so all of it is the ground, the shade inside each ring's
    /// counter too, and the rings, 8.7:1, are the frame's one mark. Its
    /// darker rows, past the ground's dither, were a second mark, and a
    /// readable heading on the popover was kept.
    func testAGroundShadingAcrossItsFrameIsTheGround() throws {
        // Arrange
        let popover = try WindowPicture.drawn(
            (0..<1_600).map { index in
                let (row, column) = index.quotientAndRemainder(dividingBy: 40)
                let ground = UInt32(0x4E - max(0, min(row, 27) - 8)) * 0x01_0101
                let ring = [6, 14, 22].first { ($0...($0 + 5)).contains(column) }
                guard (12...23).contains(row), let ring else { return ground }
                let isStroke =
                    [12, 13, 22, 23].contains(row) || ![2, 3].contains(column - ring)
                return isStroke ? 0xFFFFFF : ground
            },
            width: 40)

        // Act
        let isMisjudged = XCUIApplication.AuditFilter.isMisjudgedText(
            framed: wideFrame, in: popover)

        // Assert
        XCTAssertTrue(
            isMisjudged,
            "white on a shading ground is measured: \(popover.reading(of: wideFrame))")
    }

    /// A gray text, #636363, on a light ground that shades two levels a
    /// row darker below its first rows, #ECECEC to #D4D4D4: 4.9:1 against
    /// the ground's color, read as #E8E8E8, but 4.1:1 against its darkest
    /// shade, below the text, so the text is kept. A text on a ground
    /// that shades reads only as well as where the ground comes nearest
    /// it.
    func testATextIsMeasuredWhereItsShadingGroundComesNearestIt() throws {
        // Arrange
        let picture = try WindowPicture.drawn(
            (0..<1_600).map { index in
                let (row, column) = index.quotientAndRemainder(dividingBy: 40)
                if (10...23).contains(row), (4...28).contains(column), column % 2 == 0 {
                    return 0x636363
                }
                return UInt32(0xEC - 2 * max(0, row - 15)) * 0x01_0101
            },
            width: 40)

        // Act
        let isMisjudged = XCUIApplication.AuditFilter.isMisjudgedText(
            framed: wideFrame, in: picture)

        // Assert
        XCTAssertFalse(
            isMisjudged,
            "a text is measured on the ground's nearest shade: \(picture.reading(of: wideFrame))")
    }

    /// White strokes and after them a faint wedge, #484848 on #242424,
    /// 1.7:1, whose top edge slants a pixel over 53 columns, so that row
    /// climbs from the ground to the wedge a level at a time. A ground
    /// shades only through pixels like every pixel beside them, and each
    /// of that row's steps down to the ground or up to the wedge, so the
    /// wedge is a mark of its own, and the text is kept. Climbed a level
    /// at a time, the wedge was taken for the ground's shade, and the
    /// white, measured against it at 9.1:1, was left out.
    func testAFaintMarkWhoseEdgeSlantsGentlyIsKept() throws {
        // Arrange
        let frame = CGRect(x: 102, y: 104, width: 36, height: 10)
        let picture = try WindowPicture.drawn(
            (0..<3_200).map { index in
                let (row, column) = index.quotientAndRemainder(dividingBy: 80)
                if (10...25).contains(row), (4...18).contains(column), column % 3 != 2 {
                    return 0xFFFFFF
                }
                guard (14...21).contains(row), (22...75).contains(column) else { return 0x242424 }
                let edge = UInt32((Double(0x48 - 0x24) * Double(75 - column) / 53).rounded())
                return (row == 14 ? 0x24 + edge : 0x48) * 0x01_0101
            },
            width: 80)

        // Act
        let isMisjudged = XCUIApplication.AuditFilter.isMisjudgedText(
            framed: frame, in: picture)

        // Assert
        XCTAssertFalse(
            isMisjudged, "a faint wedge beside white is kept: \(picture.reading(of: frame))")
    }

    /// A text's frame in a window 30 points by 20: pixels 4 to 55 across,
    /// 8 to 31 down.
    private let frameOnAShadingGround = CGRect(x: 102, y: 104, width: 26, height: 12)

    /// White strokes on a ground that shades a level a row down the
    /// frame, #2B2B2D to #424244, and beside them a faint run of `color`
    /// in `rows`, as " bpm" after a tempo: two strokes two pixels wide,
    /// or what `columns` gives.
    private func faintRun(
        _ color: UInt32, inRows rows: ClosedRange<Int>, columns: Set<Int> = [40, 41, 44, 45]
    ) throws -> WindowPicture {
        try WindowPicture.drawn(
            (0..<2_400).map { index in
                let (row, column) = index.quotientAndRemainder(dividingBy: 60)
                let level = UInt32(0x2B + max(row - 8, 0))
                if (8...31).contains(row), (20...33).contains(column), column % 4 < 2 {
                    return 0xFFFFFF
                }
                if rows.contains(row), columns.contains(column) { return color }
                return level * 0x01_0100 + level + 2
            },
            width: 60)
    }

    /// A faint run, #38393B, 1.2:1 against the ground beside it, as dark
    /// as the ground lower down and like the frame's ground color: the
    /// ground's colors hold it, but not the ground's nearest it, so the
    /// picture can't tell it from the ground, the frame isn't measured,
    /// and the text is kept. Any pixel like the ground's color, or within
    /// its shades, was the ground's anywhere in the frame, and the white,
    /// read as the frame's one mark, was left out.
    func testAFaintRunAsDarkAsTheGroundElsewhereIsKept() throws {
        // Arrange
        let picture = try faintRun(0x38393B, inRows: 9...14)

        // Act
        let isMisjudged = XCUIApplication.AuditFilter.isMisjudgedText(
            framed: frameOnAShadingGround, in: picture)

        // Assert
        XCTAssertFalse(
            isMisjudged,
            "a faint run on a shading ground is kept: \(picture.reading(of: frameOnAShadingGround))"
        )
    }

    /// A faint run, #444444, where the ground is darkest, 1.4:1 against
    /// it and lighter than any shade the ground takes: it lies between
    /// the ground and the white, as an edge of the strokes would, and only
    /// its being drawn solid tells it apart. The ground beside it doesn't
    /// make it an edge, so it is a mark of its own, and the text is kept.
    /// The ground's darker shades, standing further from the ground's
    /// color than the run, made it the strokes' edge, and the white was
    /// left out.
    func testAFaintRunLighterThanTheGroundsShadesIsKept() throws {
        // Arrange
        let picture = try faintRun(0x444444, inRows: 8...13)

        // Act
        let isMisjudged = XCUIApplication.AuditFilter.isMisjudgedText(
            framed: frameOnAShadingGround, in: picture)

        // Assert
        XCTAssertFalse(
            isMisjudged,
            "a faint run on a shading ground is kept: \(picture.reading(of: frameOnAShadingGround))"
        )
    }

    /// A faint dot six pixels square, #38393B, 1.16:1 against the ground
    /// beside it, and a faint bar fourteen pixels by four, #404143,
    /// 1.27:1, each with an inside as smooth as the ground and like its
    /// colors: that inside was taken for settled ground, which the
    /// shape's edge was then like, so the shape was the ground's and the
    /// white, read as the frame's one mark, was left out. Only the ground's
    /// largest smooth stretch is settled, so neither frame is measured,
    /// and the text is kept.
    func testAFaintShapeWithAnInsideOnAShadingGroundIsKept() throws {
        // Arrange
        let dot = try faintRun(0x38393B, inRows: 9...14, columns: Set(40...45))
        let bar = try faintRun(0x404143, inRows: 12...15, columns: Set(38...51))

        // Act
        let isDotMisjudged = XCUIApplication.AuditFilter.isMisjudgedText(
            framed: frameOnAShadingGround, in: dot)
        let isBarMisjudged = XCUIApplication.AuditFilter.isMisjudgedText(
            framed: frameOnAShadingGround, in: bar)

        // Assert
        XCTAssertFalse(
            isDotMisjudged, "a faint dot is kept: \(dot.reading(of: frameOnAShadingGround))")
        XCTAssertFalse(
            isBarMisjudged, "a faint bar is kept: \(bar.reading(of: frameOnAShadingGround))")
    }
}
