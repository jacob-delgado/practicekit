import XCTest

/// The person menu, a second window and a song's time, as a person uses them.
extension XCTestCase {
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

    /// The speed trainer's count of clean runs in a row, read as `start`.
    @MainActor
    func count(beginning start: String, in window: XCUIElement) -> XCUIElement {
        window.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", start, start)
        ).firstMatch
    }

    /// Waits until `menu` names who's practicing as `label`.
    @MainActor
    func waitUntil(_ menu: XCUIElement, reads label: String) {
        expectation(for: NSPredicate(format: "label == %@", label), evaluatedWith: menu)
        waitForExpectations(timeout: 10)
    }

    /// Waits until `menu` says a session holds who's practicing, in words
    /// containing `held`, or, with nil, that none does.
    @MainActor
    func waitUntil(_ menu: XCUIElement, saysHeld held: String?) {
        let says =
            held.map { NSPredicate(format: "value CONTAINS %@", $0) }
            ?? NSPredicate(format: "NOT (value CONTAINS 'session')")
        expectation(for: says, evaluatedWith: menu)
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

    /// Brings windows forward by ⌘`, which cycles them without a menu,
    /// until `ready`: a click on a window behind only brings it forward,
    /// and one on a control another window covers lands on that window.
    @MainActor
    func bringForward(in app: XCUIApplication, until ready: () -> Bool) {
        // Once round every window, the Review window among them, which
        // isn't one of `app.windows`.
        for _ in 0...app.windows.count where !ready() {
            app.typeKey("`", modifierFlags: .command)
            sleep(1)
        }
        XCTAssertTrue(ready(), "the window wanted is in front")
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
