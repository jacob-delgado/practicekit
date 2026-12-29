import XCTest

/// The export sheet's size: as tall as the window lets it, from its
/// least height to its greatest, whatever is chosen, so nothing in it
/// moves under the pointer as a choice changes what is said, and what it
/// has no room for scrolls into sight.
final class ExportSheetSizeUITests: UITestCase {
    /// The tuning notice for Song Flat among all songs.
    private static let inStandardTuning =
        "Song Flat is in E♭ standard (half step down), so every mix of it except drums only "
        + "is also made for a guitar in standard tuning without a capo."
    /// The pitch notice for Song Detuned among all songs, the last said.
    private static let inTune =
        "Song Detuned was recorded 22 cents flat. Its mixes are put in tune with "
        + "A\u{00A0}=\u{00A0}440\u{00A0}Hz, to match a guitar tuned with a tuner."

    /// Two songs' notices under the count, said as all songs are chosen,
    /// each scroll whole into sight, and the sheet and its choices stay
    /// where they were, as the notices come and as they go; the
    /// accessibility audit passes with them shown.
    @MainActor
    func testEveryNoticeShowsWholeAndNothingInTheSheetMoves() throws {
        // Arrange: a song in another tuning and one recorded off A = 440 Hz
        let app = FixtureLibrary(songs: ["Song A", "Song Flat", "Song Detuned"]).launch()
        let sheet = Self.openExportSheet(in: app)
        let allSongs = sheet.radioButtons["All songs"]
        let sheetAt = sheet.frame
        let choiceAt = allSongs.frame

        // Act: all songs
        allSongs.click()

        // Assert: each notice whole in sight, the sheet and the choice
        // clicked where they were, and the sheet in the window
        let summary = sheet.scrollViews.containing(Self.said(Self.inTune)).firstMatch
        for notice in [Self.inStandardTuning, Self.inTune] {
            let line = sheet.staticTexts.matching(Self.said(notice)).firstMatch
            XCTAssertTrue(line.appears(within: 10), "\(notice) said")
            ColdRunUITests.scroll(summary, toShow: line)
        }
        XCTAssertEqual(sheet.frame, sheetAt, "the sheet moved as the notices came")
        XCTAssertEqual(allSongs.frame, choiceAt, "the choice moved under the pointer")
        Self.assertInTheWindow(sheet, of: app)
        try app.auditAccessibility()

        // Act: back to Song A, which has no notice
        sheet.radioButtons["Song A"].click()

        // Assert: the sheet where it was
        let inTune = sheet.staticTexts.matching(Self.said(Self.inTune)).firstMatch
        XCTAssertTrue(inTune.disappears(within: 10), "the notice gone with Song A")
        XCTAssertEqual(sheet.frame, sheetAt, "the sheet moved as the notices went")
    }

    /// At the smallest window the sheet keeps its least height, Cancel
    /// and Export in the window, and what is past it scrolls into sight;
    /// the accessibility audit passes with the last line faded.
    @MainActor
    func testAtTheSmallestWindowTheSheetStaysInIt() throws {
        // Arrange: the smallest window
        let app = FixtureLibrary(
            songs: ["Song A", "Song Flat", "Song Detuned"], screen: "800x600"
        ).launch()
        let sheet = Self.openExportSheet(in: app)

        // Act: all songs
        sheet.radioButtons["All songs"].click()

        // Assert: the sheet in the window, its audit passing, and the
        // last notice scrolled whole into sight
        let line = sheet.staticTexts.matching(Self.said(Self.inTune)).firstMatch
        XCTAssertTrue(line.appears(within: 10), "the last notice said")
        Self.assertInTheWindow(sheet, of: app)
        try app.auditAccessibility()
        let summary = sheet.scrollViews.containing(Self.said(Self.inTune)).firstMatch
        ColdRunUITests.scroll(summary, toShow: line)
    }

    /// Opens Export Practice Mixes on Song A, once it has counted Song A's
    /// mixes and settled.
    @MainActor
    private static func openExportSheet(in app: XCUIApplication) -> XCUIElement {
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10), "Song A open")
        app.typeKey("e", modifierFlags: .command)
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.staticTexts["Export Practice Mixes"].appears(within: 10), "sheet open")
        let counted = NSPredicate(
            format: "label BEGINSWITH %@ OR value BEGINSWITH %@", "Makes ", "Makes ")
        XCTAssertTrue(
            sheet.staticTexts.matching(counted).firstMatch.appears(within: 10), "Song A counted")
        return sheet
    }

    /// Words said as a text's label or value.
    private static func said(_ words: String) -> NSPredicate {
        NSPredicate(format: "label == %@ OR value == %@", words, words)
    }

    /// The sheet's top is under the window's toolbar, and Cancel and
    /// Export are within the window's frame.
    @MainActor
    private static func assertInTheWindow(
        _ sheet: XCUIElement, of app: XCUIApplication, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let toolbar = app.windows.firstMatch.toolbars.firstMatch
        XCTAssertTrue(toolbar.exists, "the window's toolbar", file: file, line: line)
        XCTAssertGreaterThanOrEqual(
            sheet.frame.minY, toolbar.frame.maxY, "the sheet over the toolbar", file: file,
            line: line)
        let window = app.windows.firstMatch.frame
        for name in ["Cancel", "Export"] {
            XCTAssertTrue(
                window.contains(sheet.buttons[name].frame), "\(name) past the window's bottom",
                file: file, line: line)
        }
    }
}
