import XCTest

/// What Song Tempo says of its click, with the beats found: the tempo it
/// plays, and what to choose or type when that isn't the tempo chosen.
final class TempoClickLineUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testAClickThatCantPlayTheTempoSaysToTypeTheOneItPlays() throws {
        // Arrange: estimated at 116, its beats found at 120, so 116, 58
        // and 232 are listed and 120 isn't
        let app = FixtureLibrary(songs: ["Song 116"]).launch()
        let check = app.openSong(estimatedAt: 116)

        // Act: Song Tempo, whose click plays once the beats are found
        check.click()

        // Assert: 120 is to be typed, as no row lists it
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        let line =
            "The click plays the beats found, 120 BPM: it can't play 116. Clicking once each "
            + "time your foot lands? Type 120. If not, keep 116."
        XCTAssertTrue(text(sheet, line).waitForExistence(timeout: 30), line)
    }

    /// The text reading `words`, found by predicate: a query by
    /// identifier refuses more than 128 characters.
    @MainActor
    private func text(_ sheet: XCUIElement, _ words: String) -> XCUIElement {
        sheet.staticTexts.matching(NSPredicate(format: "label == %@ OR value == %@", words, words))
            .firstMatch
    }
}
