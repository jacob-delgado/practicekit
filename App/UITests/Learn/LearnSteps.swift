import XCTest

/// Launches the app with one song and opens Theory and Cards, where each
/// of the page's suites starts.
@MainActor
func openLearn() -> XCUIApplication {
    let app = FixtureLibrary(songs: ["Song A"]).launch()
    XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
    app.outlines["Songs"].staticTexts["Theory and Cards"].click()
    XCTAssertTrue(app.staticTexts["Theory and Cards"].waitForExistence(timeout: 5))
    return app
}
