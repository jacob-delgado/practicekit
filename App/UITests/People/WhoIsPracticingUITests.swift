import XCTest

/// Who's practicing, one for every window: someone chosen in one window
/// or from File › Who's Practicing, someone added from the person menu, a
/// session that holds who's practicing until it closes, and the Review
/// window's take as someone else is chosen.
final class WhoIsPracticingUITests: UITestCase {
    @MainActor
    func testAPersonChosenInOneWindowPracticesInEveryWindow() throws {
        // Arrange: Alex has a goal today; Sam, chosen after, practices in
        // two windows
        let app = FixtureLibrary(songs: ["Song A"], people: ["Sam", "Alex"]).launch()
        let menu = personMenu(in: app)
        waitUntil(menu, reads: "Who's practicing: Alex")
        app.buttons["Add a Goal…"].click()
        XCTAssertTrue(app.popovers.textFields.firstMatch.appears(within: 5))
        app.popovers.textFields.firstMatch.click()
        app.typeText("Memorize the verse")
        app.popovers.buttons["Add"].click()
        XCTAssertTrue(app.checkBoxes["Memorize the verse"].appears(within: 5))
        menu.click()
        app.popovers.buttons["Sam"].click()
        waitUntil(menu, reads: "Who's practicing: Sam")
        let (front, back) = openSecondWindow(in: app)

        // Act: Alex chosen in the new window
        personMenu(in: front).click()
        app.popovers.buttons["Alex"].click()

        // Assert: the first window practices as Alex too, Today with Alex's
        // goal
        waitUntil(personMenu(in: back), reads: "Who's practicing: Alex")
        XCTAssertTrue(back.checkBoxes["Memorize the verse"].appears(within: 10))
    }

    /// A session in one window holds who's practicing in another, as its
    /// person menu says, until the session's window closes.
    ///
    /// The only check that a closing window leaves the `PersonSwitcher`
    /// (`MainWindow`'s `.onDisappear`, calling `PeopleModel.leave`):
    /// without it, the session ending as its window closes still leaves
    /// the other window's menu saying a session holds who's practicing.
    /// `PersonSwitcherTests.aPartThatLeavesMidSessionHoldsWhoIsPracticingNoMore`
    /// pins the rule, and
    /// `PersonSwitcherTests.aChoiceRefusedWhileASessionHoldsWhoIsPracticingTouchesNoPart`,
    /// its session in the second of two parts, that a session in any
    /// window holds.
    @MainActor
    func testASessionHoldsWhoIsPracticingInAnotherWindowUntilItsWindowCloses() throws {
        // Arrange: a window for the session, nothing holding who's
        // practicing
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        let (front, back) = openSessionWindow(in: app)
        XCTAssertTrue(personMenu(in: back).appears(within: 10))
        waitUntil(personMenu(in: back), saysHeld: nil)

        // Act: a session in the new window
        app.startSession()

        // Assert: switching waits in the other window too
        waitUntil(personMenu(in: back), saysHeld: "session is on")

        // Act: the session's window closed
        front.buttons[XCUIIdentifierCloseWindow].click()

        // Assert: the window left says nothing holds who's practicing
        XCTAssertTrue(app.windows.element(boundBy: 1).disappears(within: 10))
        waitUntil(personMenu(in: app), saysHeld: nil)
    }

    /// A session holds who's practicing until its summary closes, read
    /// in another window's person menu: the hold is app-wide
    /// (`PeopleModel.whyHeld`), so the session's own window reads the
    /// same. The hold, and a choice refused meanwhile, are pinned by
    /// `PersonSwitcherTests.aSessionRunningAnywhereHoldsWhoIsPracticingAsRunning`
    /// and `PersonSwitchTests.aChoiceWhileASessionHoldsWhoIsPracticingIsRefused`.
    ///
    /// The only check that a session whose summary shows holds who's
    /// practicing until Done (`WindowModels.hold`, an ended session read
    /// as `.summaryShowing`), as the menu's words say.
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

    /// The only check that Show Session brings the session's window
    /// forward (`WindowModels.showSession`, on the window `WindowReader`
    /// hands it); which session is shown is pinned by
    /// `PersonSwitcherTests.showingTheSessionShowsTheOneThatRuns`.
    @MainActor
    func testAHeldPersonMenuSaysWhyAndShowsTheSession() throws {
        // Arrange: Sam's session running in a second window
        let app = FixtureLibrary(songs: ["Song A"], people: ["Alex", "Sam"]).launch()
        waitUntil(personMenu(in: app), reads: "Who's practicing: Sam")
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
        XCTAssertTrue(why.appears(within: 5))
        XCTAssertFalse(app.popovers.buttons["Alex"].isEnabled)
        XCTAssertTrue(app.popovers.buttons["Add a Person…"].isEnabled)
        try app.auditAccessibility()

        // Act: Show Session
        app.popovers.buttons["Show Session"].click()

        // Assert: the session's window comes to the front
        let front = app.windows.element(boundBy: 0)
        XCTAssertTrue(
            front.groups["PlayerBar"].buttons["Stop Session"].appears(within: 5))
    }

    /// Someone chosen from File › Who's Practicing practices, and the
    /// menu's people then wait for the session they start, dimmed under
    /// what's left to do. On the way, Sam is added from the person menu
    /// and practices, and the Add a Person sheet passes the accessibility
    /// audit.
    ///
    /// The only check of File › Who's Practicing (`PeopleCommands`):
    /// choosing from it, its people dimmed while a session holds who's
    /// practicing, and its line saying what's left to do. A choice refused
    /// meanwhile is pinned by
    /// `PersonSwitchTests.aChoiceWhileASessionHoldsWhoIsPracticingIsRefused`.
    ///
    /// The flow test of adding from the person menu: other tests start
    /// with people added (`FixtureLibrary.people`), through the same
    /// `PeopleModel.add` its sheet calls.
    @MainActor
    func testTheMenuBarChoosesSomeoneAndWaitsForTheirSession() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"], people: ["Alex"]).launch()
        let menu = personMenu(in: app)
        waitUntil(menu, reads: "Who's practicing: Alex")

        // Act: Add a Person… from the person menu
        menu.click()
        app.popovers.buttons["Add a Person…"].click()

        // Assert: the sheet passes the audit
        XCTAssertTrue(app.sheets.staticTexts["Add a Person"].appears(within: 10))
        try app.auditAccessibility()

        // Act: Sam added
        app.sheets.textFields.firstMatch.click()
        app.typeText("Sam")
        app.sheets.buttons["Add"].click()

        // Assert: Sam practices
        waitUntil(menu, reads: "Who's practicing: Sam")

        // Act: File › Who's Practicing › Alex
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Who's Practicing"].hover()
        XCTAssertTrue(app.menuItems["Alex"].appears(within: 5))
        app.menuItems["Alex"].click()

        // Assert: Alex practices
        waitUntil(menu, reads: "Who's practicing: Alex")

        // Act: Alex's session started, and the menu opened again
        app.startSession()
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Who's Practicing"].hover()

        // Assert: the people dimmed, under what's left to do
        XCTAssertTrue(app.menuItems["Sam"].appears(within: 5), "the menu bar lists Sam")
        XCTAssertFalse(app.menuItems["Sam"].isEnabled, "the menu bar's people are dimmed")
        XCTAssertTrue(
            app.menuItems.matching(
                NSPredicate(format: "title BEGINSWITH %@", "Alex's session is on")
            )
            .firstMatch.exists, "the menu bar says what's left to do")
        app.typeKey(.escape, modifierFlags: [])
    }

    /// The Review window stays open as someone else is chosen: its take
    /// stops, and the reply is signed as the one chosen.
    ///
    /// The only check of the Review window's participant in a switch
    /// (`ReviewTakes`, joined by `ReviewView`), which stops the take
    /// playing; `PersonSwitcherTests` pins the stages' order.
    @MainActor
    func testChoosingSomeoneElseStopsTheTakeAndSignsAsThem() throws {
        // Arrange: Sam's take of Song A playing in the Review window
        let app = FixtureLibrary(songs: ["Song A"], people: ["Alex", "Sam"]).launch()
        waitUntil(personMenu(in: app), reads: "Who's practicing: Sam")
        app.outlines["Songs"].staticTexts["Today"].click()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.chooseSong("Song A")
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        app.finishSession()
        app.sheets.buttons["Done"].click()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Record"].appears(within: 10))
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(app.buttons["Stop Recording"].appears(within: 5))
        // Recording a moment, so the take holds sound to keep.
        sleep(2)
        app.typeKey("r", modifierFlags: [])
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Review This Week’s Report"].click()
        let review = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Review'"))
            .firstMatch
        XCTAssertTrue(review.buttons["Play Song A take"].appears(within: 10))
        review.buttons["Play Song A take"].click()
        XCTAssertTrue(review.buttons["Stop Song A take"].appears(within: 5))
        bringForward(in: app) { self.personMenu(in: app).isHittable }

        // Act: Alex chosen in the main window
        personMenu(in: app).click()
        app.popovers.buttons["Alex"].click()

        // Assert: the take stopped, the window open, the reply Alex's
        XCTAssertTrue(review.buttons["Play Song A take"].appears(within: 10))
        let signed = review.staticTexts.matching(
            NSPredicate(
                format: "label BEGINSWITH 'Signed as Alex.' OR value BEGINSWITH 'Signed as Alex.'")
        ).firstMatch
        XCTAssertTrue(signed.appears(within: 5))
    }
}
