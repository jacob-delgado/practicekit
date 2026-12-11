import XCTest

/// A plan past half an hour, split by breaks into stretches, each with a
/// job of its own.
final class LongPlanUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// The plan's tile for the step titled `title`, as Today shows it:
    /// "Song, 9 minutes, Song A".
    @MainActor
    private func tile(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH %@", "\(title), "))
            .firstMatch
    }

    @MainActor
    func testAnHoursPlanPutsTheSongBackTogetherInItsLastStretch() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.chooseSong("Song A")

        // Act
        app.descendants(matching: .any)["60 min"].firstMatch.click()

        // Assert: the second stretch plays the whole song through
        XCTAssertTrue(app.staticTexts["Your 1-hour plan"].waitForExistence(timeout: 5))
        let together = tile("Put it back together", in: app)
        XCTAssertTrue(together.waitForExistence(timeout: 5))
        XCTAssertTrue((together.value as? String)?.hasSuffix("Song A, start to finish") == true)
    }
}
