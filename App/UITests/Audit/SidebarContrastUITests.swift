import XCTest

/// How the audit's filter judges contrast in the sidebar, on its material,
/// by the window's picture (``WindowPicture``): a row's text with its icon
/// in its frame, a fainter run in a text, and the label the system draws
/// on the selection. The app isn't launched: the picture's pixels are all
/// there is to read.
final class SidebarContrastUITests: UITestCase {
    /// A text's frame on a whole point: pixels 10 to 29 across, rows 4 to
    /// 11, of a window at (100, 100) drawn at 2x.
    private let onAWholePoint = CGRect(x: 105, y: 102, width: 10, height: 4)

    /// The rows of `onAWholePoint`, where a row's icon is drawn.
    private let iconRows = 4..<12

    /// The middle four rows of `onAWholePoint`, where a row's words are
    /// drawn, as its letters stand shorter than its icon.
    private let wordRows = 6..<10

    /// The label of a row in these pictures, as wide as the words drawn
    /// past its icon, two and a half points, its first word all of it.
    private let rowsWords = LabelWidths(whole: 2.5, firstWord: 2.5)

    /// The canary's line in the sidebar (`UITestFaintText`), its glyphs
    /// #4A4E50 on the sidebar's #24282A, 1.8:1, as a caption added to the
    /// sidebar in the quaternary gray: measured, and kept.
    func testAFaintTextOnTheSidebarIsKept() throws {
        // Arrange
        let caption = try WindowPicture.dotted(ground: WindowPicture.darkSidebar, glyph: 0x4A4E50)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, labeled: rowsWords, in: caption)

        // Assert
        XCTAssertFalse(isLeftOut, "a faint text on the sidebar is kept")
    }

    /// A row's name in the sidebar, in the label color, white on its
    /// #24282A, 14.9:1, and 14.7:1 on the dither's lighter level, which
    /// the picture takes for the ground where they tie: left out.
    func testAReadableTextOnTheSidebarIsLeftOut() throws {
        // Arrange
        let name = try WindowPicture.dotted(ground: WindowPicture.darkSidebar, glyph: 0xFFFFFF)

        // Act
        let contrast = name.contrast(of: onAWholePoint)
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, labeled: rowsWords, in: name)

        // Assert
        XCTAssertEqual(contrast ?? 0, 14.7, accuracy: 0.05, "the glyphs against their ground")
        XCTAssertTrue(isLeftOut, "a readable text on the sidebar is left out")
    }

    /// The blue the sidebar tints its rows' icons in Dark Mode, as drawn
    /// on its material, 4.6:1.
    private let sidebarIconBlue: UInt32 = 0x5192E0

    /// A row's name in the sidebar, white, its icon in the sidebar's blue
    /// in its frame five points before it, as the sidebar's rows hold
    /// theirs: the icon told by its mark, before the name's, at 4.6:1,
    /// the name at 14.9:1, so left out.
    func testARowsNameAndIconReadingWellOnTheSidebarAreLeftOut() throws {
        // Arrange
        let row = try sidebarRow(0xFFFFFF, icon: sidebarIconBlue)

        // Act
        let whole = row.contrast(of: onAWholePoint)
        let drawn = row.iconAndWords(in: onAWholePoint, label: rowsWords)
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, labeled: rowsWords, in: row)

        // Assert
        XCTAssertNil(whole, "the frame, icon and name, isn't one text")
        XCTAssertEqual(drawn?.icon ?? 0, 4.6, accuracy: 0.05, "the icon against the sidebar")
        XCTAssertEqual(drawn?.words.count, 1, "one mark beside the icon")
        XCTAssertEqual(drawn?.words.first ?? 0, 14.9, accuracy: 0.05, "the name")
        XCTAssertTrue(isLeftOut, "a row whose name and icon read well is left out")
    }

    /// A row's icon at 3.5:1, under the text's 4.5:1 and over the 3:1
    /// WCAG asks of a graphic, before a white name: left out.
    func testARowsIconAtThreeToOneIsLeftOut() throws {
        // Arrange
        let row = try sidebarRow(0xFFFFFF, icon: 0x467DBE)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, labeled: rowsWords, in: row)

        // Assert
        XCTAssertTrue(isLeftOut, "an icon is held to a graphic's 3:1")
    }

    /// A song's row as drawn with no artwork (`songRow`): its cover in
    /// the placeholder's gray, #898E90 at 4.49:1, a white note on it, then
    /// its name in white, its strokes' edges passing through the cover's
    /// gray. The cover is the icon, the note drawn on it, so it is held to
    /// a graphic's 3:1, and the row is left out, as Song A's was where the
    /// audit failed it (2026-12-30).
    func testACoverWithItsNoteOnItIsTheRowsIcon() throws {
        // Arrange
        let row = try songRow()

        // Act
        let drawn = row.iconAndWords(in: onAWholePoint, label: rowsWords)
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, labeled: rowsWords, in: row)

        // Assert
        XCTAssertEqual(drawn?.icon ?? 0, 4.49, accuracy: 0.05, "the cover against the sidebar")
        XCTAssertTrue(isLeftOut, "a cover with its note on it, before a readable name, is left out")
    }

    /// A run at 3.5:1 with white strokes among it and straight after it,
    /// half a point apart: no icon, as a row's words stand apart from its
    /// icon, so the run is held to the text's 4.5:1, and kept.
    func testAFaintRunWithReadableStrokesAmongItIsHeldToTheText() throws {
        // Arrange
        let faint: UInt32 = 0x467DBE
        let row = try sidebarRow(
            icon: [10: faint, 11: faint, 13: faint],
            words: [12: 0xFFFFFF, 15: 0xFFFFFF, 17: 0xFFFFFF, 19: 0xFFFFFF])

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, labeled: rowsWords, in: row)

        // Assert
        XCTAssertFalse(isLeftOut, "a faint run among readable strokes is held to 4.5:1")
    }

    /// A start at 3.5:1 wider than an icon, seven points, before white
    /// words: no icon, as no icon is wider than the row is tall and two
    /// points, so held to the text's 4.5:1, and kept.
    func testAStartWiderThanAnIconIsHeldToTheText() throws {
        // Arrange
        let start = Dictionary(uniqueKeysWithValues: (10..<24).map { ($0, UInt32(0x467DBE)) })
        let row = try sidebarRow(icon: start, words: [26: 0xFFFFFF, 28: 0xFFFFFF])

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, labeled: rowsWords, in: row)

        // Assert
        XCTAssertFalse(isLeftOut, "a start wider than an icon is held to 4.5:1")
    }

    /// A text whose first mark, two points of blue at 3.5:1, comes before
    /// the rest, white, five and a half points: drawn as an icon is, but
    /// its label's first word is as wide, and the rest too narrow to hold
    /// the whole label, so it is the word, held to the text's 4.5:1, and
    /// kept. A short word was taken for an icon and held to 3:1.
    func testAShortFirstWordOfTheLabelIsHeldToTheText() throws {
        // Arrange
        let text = try sidebarRow(icon: shortStart, words: wordsPastTheStart)
        let label = LabelWidths(whole: 8.5, firstWord: 2.5)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, labeled: label, in: text)

        // Assert
        XCTAssertFalse(isLeftOut, "a short first word at 3.5:1 is held to 4.5:1")
    }

    /// The same picture, its label the five and a half points drawn after
    /// the first mark: the rest holds the whole label, so the first mark
    /// is an icon, as wide as the label's first word or not, held to
    /// 3:1, and left out.
    func testAnIconBeforeTheWholeLabelStaysAnIcon() throws {
        // Arrange
        let row = try sidebarRow(icon: shortStart, words: wordsPastTheStart)
        let label = LabelWidths(whole: 5.5, firstWord: 2.5)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, labeled: label, in: row)

        // Assert
        XCTAssertTrue(isLeftOut, "an icon at 3.5:1 before the whole label is left out")
    }

    /// The same start, two points of blue at 3.5:1, drawn as a word is,
    /// no taller than the words after it, its label those words alone, as
    /// a label naming less than is drawn gives (a first word hidden from
    /// VoiceOver): the rest holds the whole label, but an icon stands
    /// taller than its row's words, so the start is a word, held to the
    /// text's 4.5:1, and kept. It was taken for an icon and held to 3:1.
    func testAStartNoTallerThanTheWordsIsHeldToTheText() throws {
        // Arrange
        let text = try sidebarRow(words: shortStart.merging(wordsPastTheStart) { $1 })
        let label = LabelWidths(whole: 5.5, firstWord: 2.5)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, labeled: label, in: text)

        // Assert
        XCTAssertFalse(isLeftOut, "a start no taller than the words is held to 4.5:1")
    }

    /// A label's widths in the sidebar's font: its first word's, "A",
    /// about the width of an icon's column or less, and the whole's.
    func testALabelsWidthsAreMeasuredInTheSystemFont() {
        // Arrange
        let label = "A short start"

        // Act
        let widths = LabelWidths(of: label)

        // Assert
        XCTAssertEqual(widths.firstWord, 8.7, accuracy: 1.5, "the width of A at 13 points")
        XCTAssertGreaterThan(widths.whole, widths.firstWord * 5, "the whole label's")
    }

    /// The words of a text whose label is empty are its value's, as
    /// macOS gives a text's words as either: Today's row in the sidebar
    /// gives "Today" as its value.
    @MainActor
    func testATextsWordsAreItsValueWhereItsLabelIsEmpty() {
        // Arrange
        let text = ElementSnapshotDouble(.staticText, value: "A short start")

        // Act
        let widths = LabelWidths(ofTextIn: text)

        // Assert
        XCTAssertEqual(widths.firstWord, 8.7, accuracy: 1.5, "the width of A, from the value")
        XCTAssertGreaterThan(widths.whole, widths.firstWord * 5, "the whole value's")
    }

    /// The words of a row and of its cell, whose label and value are
    /// empty, are their text's, which gives them as its value: the audit
    /// fails a row and its cell as it fails their text, and the words
    /// tell its first word from an icon.
    @MainActor
    func testARowsWordsAreItsTexts() {
        // Arrange
        let text = ElementSnapshotDouble(.staticText, value: "A short start")
        let cell = ElementSnapshotDouble(.cell, children: [text])
        let row = ElementSnapshotDouble(.outlineRow, children: [cell])

        // Act
        let widths = LabelWidths(ofTextIn: row)

        // Assert
        XCTAssertEqual(widths, LabelWidths(of: "A short start"), "the row's words, its text's")
    }

    /// Two points of blue, 3.5:1 on the sidebar, at columns 10 to 13.
    private let shortStart = Dictionary(
        uniqueKeysWithValues: (10..<14).map { ($0, UInt32(0x467DBE)) })

    /// White strokes every other column from 18 to 28, past `shortStart`.
    private let wordsPastTheStart = Dictionary(
        uniqueKeysWithValues: stride(from: 18, through: 28, by: 2).map { ($0, UInt32(0xFFFFFF)) })

    /// A row's name in the quaternary gray, 1.8:1, past its icon: kept.
    func testARowsFaintNamePastItsIconOnTheSidebarIsKept() throws {
        // Arrange
        let row = try sidebarRow(0x4A4E50, icon: sidebarIconBlue)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, labeled: rowsWords, in: row)

        // Assert
        XCTAssertFalse(isLeftOut, "a row's faint name past its icon is kept")
    }

    /// A song's name in the sidebar beside a dark red square, of more
    /// pixels than the name's, a point and a half from it: two marks, the
    /// square at 1.2:1, so the name is kept, as its row's marks are
    /// measured together.
    func testATextOnTheSidebarBesideADarkSquareIsKept() throws {
        // Arrange
        let name = try WindowPicture.text(
            0xFFFFFF, beside: 0x5A1E1E, at: onAWholePoint, on: WindowPicture.darkSidebar[0])

        // Act
        let contrast = name.contrast(of: onAWholePoint)
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, labeled: rowsWords, in: name)

        // Assert
        XCTAssertNil(contrast, "the frame, square and name, isn't one text")
        XCTAssertFalse(isLeftOut, "a text beside a faint square on the sidebar is kept")
    }

    /// A borderless button's label in the sidebar in the quaternary gray,
    /// 1.8:1: measured, and kept, its label being text.
    func testAFaintControlOnTheSidebarIsKept() throws {
        // Arrange
        let button = try WindowPicture.dotted(ground: WindowPicture.darkSidebar, glyph: 0x4A4E50)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isControlLeftOutOnMaterial(
            framed: onAWholePoint, in: button)

        // Assert
        XCTAssertFalse(isLeftOut, "a faint control on the sidebar is kept")
    }

    /// A sidebar row's text in `onAWholePoint` (pixels 10 to 29 across)
    /// on the sidebar's #24282A: its icon in `icon` in the first four
    /// columns, then ten columns, five points, of the sidebar, as the
    /// sidebar's rows leave 6.5 to 10.5 between, then its words' strokes
    /// in `glyph` in columns 24 and 28, in `wordRows`.
    private func sidebarRow(_ glyph: UInt32, icon: UInt32) throws -> WindowPicture {
        try WindowPicture.drawn(
            (0..<800).map { index in
                let (row, column) = index.quotientAndRemainder(dividingBy: 40)
                if iconRows.contains(row), (10..<14).contains(column) { return icon }
                if wordRows.contains(row), column == 24 || column == 28 { return glyph }
                return WindowPicture.darkSidebar[0]
            },
            width: 40)
    }

    /// A song's row with no artwork in `onAWholePoint` (pixels 10 to 29
    /// across) on the sidebar's #24282A: its cover in `cover`, the
    /// placeholder's #898E90 unless given, in the first six columns, a
    /// white note on it in column 12, then five points of the sidebar,
    /// then its name's strokes in white in columns 26 and 28, in
    /// `wordRows`, each with an edge before it in the cover's gray, as
    /// white's edges on the sidebar pass through every gray between.
    private func songRow(cover: UInt32 = 0x898E90) throws -> WindowPicture {
        try WindowPicture.drawn(
            (0..<800).map { index in
                let (row, column) = index.quotientAndRemainder(dividingBy: 40)
                if column == 12, wordRows.contains(row) { return 0xFFFFFF }
                if iconRows.contains(row), (10..<16).contains(column) { return cover }
                guard wordRows.contains(row) else { return WindowPicture.darkSidebar[0] }
                if column == 25 || column == 27 { return cover }
                return column == 26 || column == 28 ? 0xFFFFFF : WindowPicture.darkSidebar[0]
            },
            width: 40)
    }

    /// A row's text in `onAWholePoint` (pixels 10 to 29 across) on the
    /// sidebar's material, dithered a column at a time: each column of
    /// `icon` in its color in `iconRows`, each of `words` in its color in
    /// `wordRows`, the rest the ground.
    private func sidebarRow(
        icon: [Int: UInt32] = [:], words: [Int: UInt32]
    ) throws
        -> WindowPicture
    {
        try WindowPicture.drawn(
            (0..<800).map { index in
                let (row, column) = index.quotientAndRemainder(dividingBy: 40)
                if iconRows.contains(row), let color = icon[column] { return color }
                if wordRows.contains(row), let color = words[column] { return color }
                return WindowPicture.darkSidebar[column % 2]
            },
            width: 40)
    }

    /// White `share` of the way from the sidebar's #24282A: a pixel of a
    /// glyph's edge, which covers that much of it.
    private func edge(_ share: Double) -> UInt32 {
        let (ground, white) = ([0x24, 0x28, 0x2A], [0xFF, 0xFF, 0xFF])
        return zip(ground, white).reduce(UInt32(0)) { color, levels in
            color << 8 | UInt32((Double(levels.0) + share * Double(levels.1 - levels.0)).rounded())
        }
    }

    /// A name's three strokes in white, at columns 13, 18 and 23, each
    /// with an edge either side, six shares of white between them, as
    /// antialiasing draws a glyph's edges.
    private var nameWithEdges: [Int: UInt32] {
        [
            12: edge(0.15), 13: 0xFFFFFF, 14: edge(0.3),
            17: edge(0.45), 18: 0xFFFFFF, 19: edge(0.6),
            22: edge(0.75), 23: 0xFFFFFF, 24: edge(0.9),
        ]
    }

    /// A readable name, its edges drawn: one text, measured whole.
    func testAReadableNameWithItsEdgesIsMeasuredAsOneText() throws {
        // Arrange
        let name = try sidebarRow(words: nameWithEdges)

        // Act
        let contrast = name.contrast(of: onAWholePoint)

        // Assert
        XCTAssertEqual(contrast ?? 0, 14.7, accuracy: 0.05, "the name against the sidebar")
    }

    /// A readable name, its edges drawn, and after it a short run in the
    /// quaternary gray, #4A4E50, 1.8:1, a count or a caption: its gray
    /// lies on the line from the ground to white, as an edge's does, but
    /// is drawn solid, so the name and the run are two marks, and the
    /// text is kept, as nothing shows the run reads well.
    func testAShortFaintRunAfterAReadableNameIsKept() throws {
        // Arrange
        let row = try sidebarRow(words: nameWithEdges.merging([27: 0x4A4E50]) { $1 })

        // Act
        let contrast = row.contrast(of: onAWholePoint)
        let isLeftOut = XCUIApplication.AuditFilter.isMisjudgedText(
            framed: onAWholePoint, in: row)

        // Assert
        XCTAssertNil(contrast, "a faint run beside a readable one isn't one text")
        XCTAssertFalse(isLeftOut, "a text with a faint run in it is kept")
    }

    /// A text that starts faint, in the quaternary gray, and after a word
    /// space of six points goes on in white, as a section's header in the
    /// system's gray with a count beside it does: kept, its faint start
    /// measured as well as what follows.
    func testAFaintStartBeforeAReadableRunOnTheSidebarIsKept() throws {
        // Arrange
        let text = try sidebarRow(
            words: [10: 0x4A4E50, 12: 0x4A4E50, 25: 0xFFFFFF, 27: 0xFFFFFF])

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, labeled: rowsWords, in: text)

        // Assert
        XCTAssertFalse(isLeftOut, "a text that starts faint is kept")
    }

    /// A row's icon in the quaternary gray, three points wide, then its
    /// words in white, five points on: kept, as the icon, a mark that
    /// says what the row is, is measured too.
    func testAFaintIconBeforeReadableWordsOnTheSidebarIsKept() throws {
        // Arrange
        let icon = Dictionary(uniqueKeysWithValues: (10..<16).map { ($0, UInt32(0x4A4E50)) })
        let row = try sidebarRow(icon: icon, words: [26: 0xFFFFFF, 28: 0xFFFFFF])

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, labeled: rowsWords, in: row)

        // Assert
        XCTAssertFalse(isLeftOut, "a row with a faint icon is kept")
    }

    /// A text drawn in all but the sidebar's own color, 1.06:1: no mark
    /// stands from the ground, so nothing shows its words read well, and
    /// it is kept. An empty set of words was taken for words that all
    /// read well.
    func testATextDrawnInTheSidebarsOwnColorIsKept() throws {
        // Arrange
        let unseen = try WindowPicture.dotted(ground: WindowPicture.darkSidebar, glyph: 0x282C2E)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, labeled: rowsWords, in: unseen)

        // Assert
        XCTAssertFalse(isLeftOut, "a text that draws nothing on the sidebar is kept")
    }

    /// A song's row whose cover, #A0A4A6, reads well on the sidebar, but
    /// whose white note on it reads at 2.5:1 against it: what is drawn on
    /// the icon is held to a graphic's 3:1 against the icon, and the row
    /// is kept.
    func testANoteFaintOnItsCoverIsKept() throws {
        // Arrange
        let row = try songRow(cover: 0xA0A4A6)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, labeled: rowsWords, in: row)

        // Assert
        XCTAssertFalse(isLeftOut, "a note at 2.5:1 on its cover is kept")
    }

    /// The same short blue start before white words, the text's words not
    /// known, its label and value empty: nothing shows the start is an
    /// icon, not a short first word, so it is held to the text's 4.5:1,
    /// and kept.
    func testAStartBeforeWordsNotKnownIsHeldToTheText() throws {
        // Arrange
        let text = try sidebarRow(icon: shortStart, words: wordsPastTheStart)
        let unknown = LabelWidths(whole: 0, firstWord: 0)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, labeled: unknown, in: text)

        // Assert
        XCTAssertFalse(isLeftOut, "a start before words not known is held to 4.5:1")
    }

    /// The same picture, its label wider than the rest drawn, as a sidebar
    /// set to a smaller size draws it, or a label that says more than is
    /// drawn: the rest doesn't hold the whole label, so the start may be
    /// a word, though no wider than the label's first, held to 4.5:1, and
    /// kept.
    func testAStartBeforeLessThanTheWholeLabelIsHeldToTheText() throws {
        // Arrange
        let text = try sidebarRow(icon: shortStart, words: wordsPastTheStart)
        let label = LabelWidths(whole: 8.5, firstWord: 5)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isLeftOutInSidebar(
            framed: onAWholePoint, labeled: label, in: text)

        // Assert
        XCTAssertFalse(isLeftOut, "a start before less than the whole label is held to 4.5:1")
    }

    /// A symbol in the sidebar in a gray at 2:1, #565656: under the 3:1
    /// WCAG asks of a graphic, so kept.
    func testAFaintGraphicInTheSidebarIsKept() throws {
        // Arrange
        let symbol = try WindowPicture.dotted(ground: WindowPicture.darkSidebar, glyph: 0x565656)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isGraphicLeftOutInSidebar(
            framed: onAWholePoint, in: symbol)

        // Assert
        XCTAssertFalse(isLeftOut, "a symbol at 2:1 in the sidebar is kept")
    }

    /// A symbol in the sidebar at 3.3:1, #787878: left out, as a graphic
    /// is held to 3:1.
    func testAGraphicAtThreeToOneInTheSidebarIsLeftOut() throws {
        // Arrange
        let symbol = try WindowPicture.dotted(ground: WindowPicture.darkSidebar, glyph: 0x787878)

        // Act
        let isLeftOut = XCUIApplication.AuditFilter.isGraphicLeftOutInSidebar(
            framed: onAWholePoint, in: symbol)

        // Assert
        XCTAssertTrue(isLeftOut, "a symbol at 3.3:1 in the sidebar is left out")
    }
}
