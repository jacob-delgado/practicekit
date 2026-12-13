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
    func testASessionInOneWindowHoldsThePersonMenuInAnother() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        let (_, back) = openSessionWindow(in: app)
        XCTAssertTrue(personMenu(in: back).waitForExistence(timeout: 10))
        waitUntil(personMenu(in: back), saysHeld: nil)

        // Act: a session in the new window
        app.startSession()

        // Assert: switching waits in the other window too
        waitUntil(personMenu(in: back), saysHeld: "session is on")
    }

    @MainActor
    func testClosingAWindowMidSessionFreesThePersonMenuInAnother() throws {
        // Arrange: a session in the new window dims the first's menu
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        let (front, back) = openSessionWindow(in: app)
        app.startSession()
        waitUntil(personMenu(in: back), saysHeld: "session is on")

        // Act: the session's window closed
        front.buttons[XCUIIdentifierCloseWindow].click()

        // Assert: the window left can switch who's practicing again
        XCTAssertTrue(app.windows.element(boundBy: 1).waitForNonExistence(timeout: 10))
        waitUntil(personMenu(in: app), saysHeld: nil)
    }

    @MainActor
    func testThePersonMenuSaysWhatIsLeftUntilTheSessionsSummaryCloses() throws {
        // Arrange: a session in the new window holds the first's menu
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        let (front, back) = openSessionWindow(in: app)
        app.startSession()
        waitUntil(personMenu(in: back), saysHeld: "session is on")

        // Act: the session stopped, its summary showing
        app.stopSession()

        // Assert: switching still waits while the summary shows, for Done
        XCTAssertTrue(front.sheets.buttons["Done"].exists)
        waitUntil(personMenu(in: back), saysHeld: "Click Done")

        // Act: the summary closed
        front.sheets.buttons["Done"].click()

        // Assert: the other window can switch who's practicing again
        waitUntil(personMenu(in: back), saysHeld: nil)
    }

    @MainActor
    func testAHeldPersonMenuSaysWhyAndShowsTheSession() throws {
        // Arrange: Sam's session running in a second window
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        addPerson("Alex", in: app)
        addPerson("Sam", in: app)
        _ = openSessionWindow(in: app)
        app.startSession()
        bringForward(in: app) {
            !app.windows.element(boundBy: 0).groups["PlayerBar"].buttons["Stop Session"].exists
        }

        // Act: the first window's person menu opened
        personMenu(in: app.windows.element(boundBy: 0)).click()

        // Assert: what's left to do, the people dimmed, Add still there
        let why = app.popovers.staticTexts.matching(
            NSPredicate(
                format: "label BEGINSWITH %@ OR value BEGINSWITH %@", "Sam's session is on",
                "Sam's session is on")
        ).firstMatch
        XCTAssertTrue(why.waitForExistence(timeout: 5))
        XCTAssertFalse(app.popovers.buttons["Alex"].isEnabled)
        XCTAssertTrue(app.popovers.buttons["Add a Person…"].isEnabled)
        try app.auditAccessibility()

        // Act: Show Session
        app.popovers.buttons["Show Session"].click()

        // Assert: the session's window comes to the front
        let front = app.windows.element(boundBy: 0)
        XCTAssertTrue(
            front.groups["PlayerBar"].buttons["Stop Session"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testSomeoneCanBeChosenFromTheMenuBar() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        addPerson("Alex", in: app)
        addPerson("Sam", in: app)

        // Act: File › Who's Practicing › Alex
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Who's Practicing"].hover()
        XCTAssertTrue(app.menuItems["Alex"].waitForExistence(timeout: 5))
        app.menuItems["Alex"].click()

        // Assert
        waitUntil(personMenu(in: app), reads: "Who's practicing: Alex")
    }

    @MainActor
    func testTheMenuBarsPeopleWaitForTheSession() throws {
        // Arrange: Sam's session running
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        addPerson("Alex", in: app)
        addPerson("Sam", in: app)
        app.startSession()

        // Act
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Who's Practicing"].hover()

        // Assert: the people dimmed, under what's left to do
        XCTAssertTrue(app.menuItems["Alex"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.menuItems["Alex"].isEnabled)
        XCTAssertTrue(
            app.menuItems.matching(
                NSPredicate(format: "title BEGINSWITH %@", "Sam's session is on")
            )
            .firstMatch.exists)
        app.typeKey(.escape, modifierFlags: [])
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
