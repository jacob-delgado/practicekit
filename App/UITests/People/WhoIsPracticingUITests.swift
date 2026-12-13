import XCTest

/// Who's practicing, one for every window, and a session that holds them
/// until it closes.
final class WhoIsPracticingUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testAPersonChosenInOneWindowPracticesInEveryWindow() throws {
        // Arrange: Alex has a goal today; Sam, added after, practices in
        // two windows
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        addPerson("Alex", in: app)
        app.buttons["Add a Goal…"].click()
        XCTAssertTrue(app.popovers.textFields.firstMatch.waitForExistence(timeout: 5))
        app.popovers.textFields.firstMatch.click()
        app.typeText("Memorize the verse")
        app.popovers.buttons["Add"].click()
        XCTAssertTrue(app.checkBoxes["Memorize the verse"].waitForExistence(timeout: 5))
        addPerson("Sam", in: app)
        let (front, back) = openSecondWindow(in: app)

        // Act: Alex chosen in the new window
        personMenu(in: front).click()
        app.popovers.buttons["Alex"].click()

        // Assert: the first window practices as Alex too, Today with Alex's
        // goal
        waitUntil(personMenu(in: back), reads: "Who's practicing: Alex")
        XCTAssertTrue(back.checkBoxes["Memorize the verse"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testASessionInOneWindowDimsThePersonMenuInAnother() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        let (_, back) = openSessionWindow(in: app)
        XCTAssertTrue(personMenu(in: back).waitForExistence(timeout: 10))
        XCTAssertTrue(personMenu(in: back).isEnabled)

        // Act: a session in the new window
        app.startSession()

        // Assert: switching waits in the other window too
        waitUntil(personMenu(in: back), isEnabled: false)
    }

    @MainActor
    func testClosingAWindowMidSessionFreesThePersonMenuInAnother() throws {
        // Arrange: a session in the new window dims the first's menu
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        let (front, back) = openSessionWindow(in: app)
        app.startSession()
        waitUntil(personMenu(in: back), isEnabled: false)

        // Act: the session's window closed
        front.buttons[XCUIIdentifierCloseWindow].click()

        // Assert: the window left can switch who's practicing again
        XCTAssertTrue(app.windows.element(boundBy: 1).waitForNonExistence(timeout: 10))
        waitUntil(personMenu(in: app), isEnabled: true)
    }

    @MainActor
    func testThePersonMenuStaysDimmedUntilTheSessionsSummaryCloses() throws {
        // Arrange: a session in the new window dims the first's menu
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        let (front, back) = openSessionWindow(in: app)
        app.startSession()
        waitUntil(personMenu(in: back), isEnabled: false)

        // Act: the session stopped, its summary showing
        app.stopSession()

        // Assert: switching still waits while the summary shows
        XCTAssertTrue(front.sheets.buttons["Done"].exists)
        XCTAssertFalse(personMenu(in: back).isEnabled)

        // Act: the summary closed
        front.sheets.buttons["Done"].click()

        // Assert: the other window can switch who's practicing again
        waitUntil(personMenu(in: back), isEnabled: true)
    }

    @MainActor
    func testChoosingSomeoneElseStopsTheTakeAndSignsAsThem() throws {
        // Arrange: Sam's take of Song A playing in the Review window
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        addPerson("Alex", in: app)
        addPerson("Sam", in: app)
        app.outlines["Songs"].staticTexts["Today"].click()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.chooseSong("Song A")
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        app.finishSession()
        app.sheets.buttons["Done"].click()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Record"].waitForExistence(timeout: 10))
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(app.buttons["Stop Recording"].waitForExistence(timeout: 5))
        sleep(2)
        app.typeKey("r", modifierFlags: [])
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Review This Week’s Report"].click()
        let review = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Review'"))
            .firstMatch
        XCTAssertTrue(review.buttons["Play Song A take"].waitForExistence(timeout: 10))
        review.buttons["Play Song A take"].click()
        XCTAssertTrue(review.buttons["Stop Song A take"].waitForExistence(timeout: 5))
        bringForward(in: app) { self.personMenu(in: app).isHittable }

        // Act: Alex chosen in the main window
        personMenu(in: app).click()
        app.popovers.buttons["Alex"].click()

        // Assert: the take stopped, the window open, the reply Alex's
        XCTAssertTrue(review.buttons["Play Song A take"].waitForExistence(timeout: 10))
        let signed = review.staticTexts.matching(
            NSPredicate(
                format: "label BEGINSWITH 'Signed as Alex.' OR value BEGINSWITH 'Signed as Alex.'")
        ).firstMatch
        XCTAssertTrue(signed.waitForExistence(timeout: 5))
    }
}
