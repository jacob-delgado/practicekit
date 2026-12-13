import XCTest

final class PeopleUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testAddingAPersonSwitchesToThem() throws {
        // Arrange
        let app = openAddPerson()
        app.sheets.textFields.firstMatch.click()
        app.typeText("Sam")

        // Act
        app.buttons["Add"].click()

        // Assert
        let switched = NSPredicate(format: "label == %@", "Who's practicing: Sam")
        expectation(for: switched, evaluatedWith: personMenu(in: app))
        waitForExpectations(timeout: 10)
    }

    @MainActor
    func testTheAddPersonSheetPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = openAddPerson()

        // Act & Assert
        try app.auditAccessibility()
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
    func testChoosingSomeoneElsePausesTheSongAndStartsTheirOwnTime() throws {
        // Arrange: Alex plays a song a minute long for half of it, long
        // enough to count as a minute: time shows in whole minutes
        let app = FixtureLibrary(songs: ["Long Song"]).launch()
        addPerson("Sam", in: app)
        addPerson("Alex", in: app)
        app.outlines["Songs"].staticTexts["Long Song"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.buttons["Play"].click()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 10))
        sleep(35)
        let menu = personMenu(in: app)

        // Act: Sam chosen while it plays
        menu.click()
        app.popovers.buttons["Sam"].click()

        // Assert: paused, and none of Alex's time is Sam's
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        XCTAssertTrue(time(reading: "0 min just playing", in: app))

        // Act: Sam plays as long from the start, as the song is too short
        // for both from where it is, then Alex is chosen again and the song
        // opened afresh
        app.buttons["Stop the Song"].click()
        app.buttons["Play"].click()
        sleep(35)
        app.buttons["Pause"].click()
        let samsTime = time(reading: "1 min just playing", in: app)
        menu.click()
        app.popovers.buttons["Alex"].click()
        waitUntil(menu, reads: "Who's practicing: Alex")
        app.outlines["Songs"].staticTexts["Today"].click()
        app.outlines["Songs"].staticTexts["Long Song"].click()

        // Assert: what each played after the switch is their own
        XCTAssertTrue(samsTime, "Sam's playing after the switch is his")
        XCTAssertTrue(time(reading: "1 min just playing", in: app))
    }

    @MainActor
    func testChoosingSomeoneElseInAnotherWindowStopsTheAmpAndLoadsTheirRig() throws {
        // Arrange: Sam plays through his rig, Drive on, in the first window
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        addPerson("Alex", in: app)
        addPerson("Sam", in: app)
        app.outlines["Songs"].staticTexts["Play"].click()
        let drive = app.checkBoxes["Drive pedal"]
        XCTAssertTrue(drive.waitForExistence(timeout: 5))
        drive.click()
        app.buttons["Turn Amp On"].click()
        XCTAssertTrue(app.buttons["Turn Amp Off"].firstMatch.waitForExistence(timeout: 5))
        let (front, back) = openSecondWindow(in: app)

        // Act: Alex chosen in the new window
        personMenu(in: front).click()
        app.popovers.buttons["Alex"].click()

        // Assert: the first window's amp is off, on Alex's own rig
        XCTAssertTrue(back.buttons["Turn Amp On"].waitForExistence(timeout: 10))
        XCTAssertEqual(back.checkBoxes["Drive pedal"].value as? Int, 0)
    }

    @MainActor
    func testChoosingSomeoneElseInAnotherWindowStopsThePlayAlong() throws {
        // Arrange: Sam's drum groove playing on Play, in the first window
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        addPerson("Alex", in: app)
        addPerson("Sam", in: app)
        app.outlines["Songs"].staticTexts["Play"].click()
        let groove = app.radioButtons["Groove"]
        app.scrollPlay(toShow: groove)
        groove.click()
        app.buttons["Start Groove"].click()
        XCTAssertTrue(app.buttons["Stop Groove"].waitForExistence(timeout: 5))
        let (front, back) = openSecondWindow(in: app)

        // Act: Alex chosen in the new window
        personMenu(in: front).click()
        app.popovers.buttons["Alex"].click()

        // Assert: the groove has stopped in the first window
        waitUntil(personMenu(in: back), reads: "Who's practicing: Alex")
        XCTAssertTrue(back.buttons["Start Groove"].waitForExistence(timeout: 10))
        XCTAssertFalse(back.buttons["Stop Groove"].exists)
    }

    @MainActor
    func testChoosingSomeoneElseInAnotherWindowStopsTheSetlist() throws {
        // Arrange: Sam's setlist playing its first song, a minute long, in
        // the first window
        let app = FixtureLibrary(songs: ["Song Long", "Song B"]).launch()
        addPerson("Alex", in: app)
        addPerson("Sam", in: app)
        app.outlines["Songs"].staticTexts["Setlists"].click()
        app.buttons["New Setlist…"].click()
        let name = app.sheets.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.click()
        name.typeText("Friday")
        app.typeKey(.return, modifierFlags: [])
        app.buttons["Add Songs…"].click()
        for song in ["Song Long", "Song B"] {
            let tick = app.sheets.checkBoxes[song]
            XCTAssertTrue(tick.waitForExistence(timeout: 5))
            tick.click()
        }
        app.sheets.buttons["Add"].click()
        app.buttons["Play Setlist"].click()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Stop Setlist"].exists)
        let (front, back) = openSecondWindow(in: app)

        // Act: Alex chosen in the new window
        personMenu(in: front).click()
        app.popovers.buttons["Alex"].click()

        // Assert: the first window's setlist has stopped, its song paused
        waitUntil(personMenu(in: back), reads: "Who's practicing: Alex")
        XCTAssertTrue(back.buttons["Stop Setlist"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(back.buttons["Play"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testAReportBeingMadeStaysWithWhoeverItWasOpenedFor() throws {
        // Arrange: Sam's session today has a note, offered to keep private
        // in his report, opened in a second window
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        addPerson("Alex", in: app)
        addPerson("Sam", in: app)
        app.startSession()
        app.finishSession()
        app.sheets.buttons["Add a Note…"].click()
        XCTAssertTrue(app.sheets.textFields.firstMatch.waitForExistence(timeout: 5))
        app.typeText("Chorus change still slow")
        app.sheets.buttons["Done"].click()
        let (_, back) = openSecondWindow(in: app)
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()
        let note = app.sheets.checkBoxes.matching(
            NSPredicate(format: "label CONTAINS %@", "Chorus change still slow")
        ).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5))

        // Act: Alex chosen in the first window, then the report's days
        // changed, which reads them again. Its window is brought back in
        // front first (Command-`): the first window, now in front, covers
        // the sheet, and a click there would land on it.
        personMenu(in: back).click()
        app.popovers.buttons["Alex"].click()
        waitUntil(personMenu(in: app), reads: "Who's practicing: Alex")
        app.typeKey("`", modifierFlags: .command)
        let month = app.sheets.radioButtons["30 Days"]
        wait(
            for: [
                expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: month)
            ],
            timeout: 5)
        month.click()

        // Assert: still Sam's report, with his note to keep private
        expectation(for: NSPredicate(format: "value == 1"), evaluatedWith: month)
        waitForExpectations(timeout: 5)
        let nothing = "No practice or recordings in these days yet, so there's nothing to share."
        XCTAssertFalse(
            app.sheets.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", nothing, nothing)
            ).firstMatch.waitForExistence(timeout: 3))
        XCTAssertTrue(note.exists)
    }

    @MainActor
    func testASongsTimeGoesWithItsPersonRemovedMidPlay() throws {
        // Arrange: Sam, added after the first person, plays a song a minute
        // long for half of it, long enough to count as a minute
        let app = FixtureLibrary(songs: ["Long Song"]).launch()
        let menu = personMenu(in: app)
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        let first = menu.label
        addPerson("Sam", in: app)
        app.outlines["Songs"].staticTexts["Long Song"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.buttons["Play"].click()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 10))
        sleep(35)

        // Act: Sam removed in Settings while it plays
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["People"].waitForExistence(timeout: 10))
        app.toolbars.buttons["People"].click()
        app.buttons["Remove Sam"].click()
        app.sheets.buttons["Remove Sam"].firstMatch.click()
        app.windows["com_apple_SwiftUI_Settings_window"].buttons[XCUIIdentifierCloseWindow].click()

        // Assert: the first person practices, the song paused, none of
        // Sam's time theirs, and nothing said it couldn't be saved
        waitUntil(menu, reads: first)
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.outlines["Songs"].staticTexts["Today"].click()
        app.outlines["Songs"].staticTexts["Long Song"].click()
        XCTAssertTrue(time(reading: "0 min just playing", in: app))
        XCTAssertFalse(app.descendants(matching: .any)["Library problem"].exists)
    }

    @MainActor
    func testAPersonAddedInSettingsIsInAnOpenWindowsMenu() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(personMenu(in: app).waitForExistence(timeout: 10))
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["People"].waitForExistence(timeout: 10))
        app.toolbars.buttons["People"].click()

        // Act: Alex, then Sam, added in Settings
        for name in ["Alex", "Sam"] {
            app.buttons["Add Person…"].click()
            XCTAssertTrue(app.sheets.textFields.firstMatch.waitForExistence(timeout: 5))
            app.sheets.textFields.firstMatch.click()
            app.typeText(name)
            app.sheets.buttons["Add"].click()
            XCTAssertTrue(app.sheets.firstMatch.waitForNonExistence(timeout: 5))
        }
        app.windows["com_apple_SwiftUI_Settings_window"].buttons[XCUIIdentifierCloseWindow].click()

        // Assert: the window's menu has both, Sam practicing
        let menu = personMenu(in: app)
        waitUntil(menu, reads: "Who's practicing: Sam")
        menu.click()
        XCTAssertTrue(app.popovers.buttons["Alex"].waitForExistence(timeout: 5))
    }
}

/// The person menu, a second window and a song's time, as a person uses them.
private extension PeopleUITests {
    /// The person menu in `element`: the app, or one of its windows.
    @MainActor
    func personMenu(in element: XCUIElement) -> XCUIElement {
        element.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Who's practicing")).firstMatch
    }

    @MainActor
    func openAddPerson() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        let menu = personMenu(in: app)
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.click()
        app.popovers.buttons["Add a Person…"].click()
        XCTAssertTrue(app.sheets.staticTexts["Add a Person"].waitForExistence(timeout: 10))
        return app
    }

    /// Adds `name` from the person menu of the app's only window; waits
    /// until they are practicing.
    @MainActor
    func addPerson(_ name: String, in app: XCUIApplication) {
        let menu = personMenu(in: app)
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.click()
        app.popovers.buttons["Add a Person…"].click()
        XCTAssertTrue(app.sheets.textFields.firstMatch.waitForExistence(timeout: 10))
        app.sheets.textFields.firstMatch.click()
        app.typeText(name)
        app.sheets.buttons["Add"].click()
        waitUntil(menu, reads: "Who's practicing: \(name)")
    }

    /// Waits until `menu` names who's practicing as `label`.
    @MainActor
    func waitUntil(_ menu: XCUIElement, reads label: String) {
        expectation(for: NSPredicate(format: "label == %@", label), evaluatedWith: menu)
        waitForExpectations(timeout: 10)
    }

    /// Waits until `menu` is dimmed, or until it isn't.
    @MainActor
    func waitUntil(_ menu: XCUIElement, isEnabled: Bool) {
        let enabled = NSPredicate(format: isEnabled ? "isEnabled == true" : "isEnabled == false")
        expectation(for: enabled, evaluatedWith: menu)
        waitForExpectations(timeout: 10)
    }

    /// Opens a second main window, in front of the first. Only the front
    /// window is clicked after: a click on the other would bring it to the
    /// front and swap the two.
    @MainActor
    func openSecondWindow(
        in app: XCUIApplication
    ) -> (front: XCUIElement, back: XCUIElement) {
        app.typeKey("n", modifierFlags: .command)
        let back = app.windows.element(boundBy: 1)
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        let front = app.windows.element(boundBy: 0)
        // Settled on Today, shown once the window has read the songs: a
        // popover opened while it redraws to show them can close at once.
        XCTAssertTrue(
            front.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        return (front, back)
    }

    /// A second window in front, on Today, for a session; the first stays
    /// on Journal, so the session's steps find only the new window's Today.
    @MainActor
    func openSessionWindow(
        in app: XCUIApplication
    ) -> (front: XCUIElement, back: XCUIElement) {
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        app.outlines["Songs"].staticTexts["Journal"].click()
        return openSecondWindow(in: app)
    }

    /// Whether the song's time line comes to end with `text` within ten
    /// seconds: "0 min practiced, 1 min just playing".
    @MainActor
    func time(reading text: String, in app: XCUIApplication) -> Bool {
        let line = app.staticTexts.matching(
            NSPredicate(format: "label ENDSWITH %@ OR value ENDSWITH %@", text, text))
        let shown = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "count > 0"), object: line)
        return XCTWaiter.wait(for: [shown], timeout: 10) == .completed
    }
}
