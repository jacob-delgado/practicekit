import XCTest

/// The export sheet's size: it grows to show what it says whole, as far
/// as the window lets it, and never shrinks while it shows, so nothing
/// moves under the pointer as a choice changes what is said.
final class ExportSheetSizeUITests: UITestCase {
    /// The tuning notice for Song Flat among all songs.
    private static let inStandardTuning =
        "Song Flat is in E♭ standard (half step down), so every mix of it except drums only "
        + "is also made for a guitar in standard tuning without a capo."
    /// The pitch notice for Song Detuned among all songs, the last said.
    private static let inTune =
        "Song Detuned was recorded 22 cents flat. Its mixes are put in tune with "
        + "A\u{00A0}=\u{00A0}440\u{00A0}Hz, to match a guitar tuned with a tuner."

    /// Two songs' notices under the count show whole, never cut off
    /// unseen at the sheet's bottom: the sheet grows to show them, its
    /// buttons still in the window, and keeps that height as they go.
    @MainActor
    func testTheSheetGrowsToShowEveryNoticeWhole() throws {
        // Arrange: a song in another tuning and one recorded off A = 440 Hz
        let app = FixtureLibrary(songs: ["Song A", "Song Flat", "Song Detuned"]).launch()
        let sheet = Self.openExportSheet(in: app)

        // Act: all songs
        sheet.radioButtons["All songs"].click()

        // Assert: both notices whole in sight, the sheet in the window
        let summary = sheet.scrollViews.containing(Self.said(Self.inTune)).firstMatch
        for notice in [Self.inStandardTuning, Self.inTune] {
            let line = sheet.staticTexts.matching(Self.said(notice)).firstMatch
            XCTAssertTrue(line.appears(within: 10), "\(notice) said")
            XCTAssertTrue(line.isHittable, "\(notice) out of sight")
            XCTAssertTrue(summary.frame.contains(line.frame), "\(notice) cut off")
        }
        Self.assertInTheWindow(sheet, of: app)

        // Act: back to Song A, which has no notice
        let grown = sheet.frame
        sheet.radioButtons["Song A"].click()

        // Assert: the sheet as tall as it grew
        let inTune = sheet.staticTexts.matching(Self.said(Self.inTune)).firstMatch
        XCTAssertTrue(inTune.disappears(within: 10), "the notice gone with Song A")
        XCTAssertEqual(sheet.frame, grown, "the sheet shrank under the pointer")
    }

    /// At the smallest window the sheet grows only as far as the window
    /// lets it, Cancel and Export in the window, and what is past that
    /// scrolls into sight.
    @MainActor
    func testTheSheetGrowsOnlyAsFarAsTheSmallestWindowLetsIt() throws {
        // Arrange: the smallest window
        let app = FixtureLibrary(
            songs: ["Song A", "Song Flat", "Song Detuned"], screen: "800x600"
        ).launch()
        let sheet = Self.openExportSheet(in: app)

        // Act: all songs
        sheet.radioButtons["All songs"].click()

        // Assert: the sheet in the window, and the last notice scrolled
        // whole into sight
        let line = sheet.staticTexts.matching(Self.said(Self.inTune)).firstMatch
        XCTAssertTrue(line.appears(within: 10), "the last notice said")
        Self.assertInTheWindow(sheet, of: app)
        let summary = sheet.scrollViews.containing(Self.said(Self.inTune)).firstMatch
        ColdRunUITests.scroll(summary, toShow: line)
    }

    /// Opens Export Practice Mixes on Song A.
    @MainActor
    private static func openExportSheet(in app: XCUIApplication) -> XCUIElement {
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10), "Song A open")
        app.typeKey("e", modifierFlags: .command)
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.staticTexts["Export Practice Mixes"].appears(within: 10), "sheet open")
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
