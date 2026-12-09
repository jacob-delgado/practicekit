import XCTest

/// The one-minute changes drill (docs/design.md, *Guided step views*):
/// counted in with the click, so the first change isn't lost; stopped or
/// started over while it runs.
final class MinuteDrillUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// A five-minute session on A to D, chosen without a song, at its
    /// drill, with the click at `clickBPM`: at 30 BPM a one-bar count-in
    /// lasts 8 seconds, long enough to act in.
    @MainActor
    private func drillAToD(clickBPM: Int = 100) -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"], screen: "1600x1000").launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        let bar = app.groups["PlayerBar"]
        for _ in stride(from: 100, to: clickBPM, by: -5) { bar.buttons["Slower"].click() }
        app.chooseDrill("Chord changes")
        let from = app.sheets.radioGroups.matching(identifier: "From").firstMatch
        XCTAssertTrue(from.waitForExistence(timeout: 5))
        from.radioButtons["A"].click()
        app.sheets.radioGroups.matching(identifier: "To").firstMatch.radioButtons["D"].click()
        app.sheets.buttons["Choose"].click()
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.staticTexts["A to D"].waitForExistence(timeout: 10))
        app.radioButtons["2. Practice Changes"].click()
        return app
    }

    private static let countingIn = "Counting in: start changing on the beat after the count."
    private static let howMany = "Time. How many clean changes?"

    @MainActor
    func testTheMinuteIsCountedInAndStopsWithoutACount() throws {
        // Arrange
        let app = drillAToD(clickBPM: 30)

        // Act: start
        app.buttons["Start the Minute"].click()

        // Assert: counted in, with Stop and Restart
        XCTAssertTrue(app.staticTexts[Self.countingIn].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Restart the Minute"].exists)
        try app.auditAccessibility()

        // Act: stop
        app.buttons["Stop the Minute"].click()

        // Assert: ready again, and no count asked once the minute would
        // have ended
        XCTAssertTrue(app.buttons["Start the Minute"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts[Self.howMany].waitForExistence(timeout: 12))
    }

    @MainActor
    func testRestartStartsTheMinuteOverCountedIn() throws {
        // Arrange: 5 seconds into the 8-second count-in, then 2 of minute
        let app = drillAToD(clickBPM: 30)
        app.buttons["Start the Minute"].click()
        XCTAssertTrue(app.staticTexts[Self.countingIn].waitForExistence(timeout: 5))
        sleep(5)

        // Act
        app.buttons["Restart the Minute"].click()

        // Assert: not over when the first would have been, then over
        XCTAssertFalse(app.staticTexts[Self.howMany].waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts[Self.howMany].waitForExistence(timeout: 10))
    }
}
