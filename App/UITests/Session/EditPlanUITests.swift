import XCTest

/// Edit Plan: headed as Today heads the plan, and its steps moved and
/// removed as a Mac list's rows are.
final class EditPlanUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testEditPlanHeadsAFirstSittingAsTodayDoes() throws {
        // Arrange: Song A for 91 minutes, the first of two sittings
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.chooseSong("Song A")
        app.descendants(matching: .any)["60 min"].firstMatch.click()
        app.descendants(matching: .any)["Other"].firstMatch.click()
        let more = app.buttons["More Minutes"]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        for _ in 0..<31 { more.click() }
        XCTAssertTrue(
            app.staticTexts["First sitting: 46 of your 91 minutes"].waitForExistence(timeout: 5))

        // Act
        app.buttons["Edit Plan…"].click()

        // Assert: the day's minutes kept in the heading, not lost to the
        // sitting's
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(
            sheet.staticTexts["First sitting: 46 of your 91 minutes"].waitForExistence(timeout: 5))
        XCTAssertFalse(sheet.staticTexts["Your 46-minute plan"].exists)
    }
}
