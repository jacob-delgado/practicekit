import XCTest

/// Steps the report's UI tests share: on to this week's report, open
/// for review.
extension XCTestCase {
    /// Asks for this week's report to be reviewed, from the File menu,
    /// and returns the review window.
    @MainActor
    func reviewThisWeek(in app: XCUIApplication) -> XCUIElement {
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Review This Week’s Report"].click()
        return app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Review'")).firstMatch
    }
}
