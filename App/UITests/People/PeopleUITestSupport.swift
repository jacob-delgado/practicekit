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
        XCTAssertTrue(menu.appears(within: 10))
        menu.click()
        app.popovers.buttons["Add a Person…"].click()
        XCTAssertTrue(app.sheets.staticTexts["Add a Person"].appears(within: 10))
        return app
    }

    /// Adds `name` from the person menu of the app's only window; waits
    /// until they are practicing. A failure is reported at the caller's
    /// `file` and `line`.
    @MainActor
    func addPerson(
        _ name: String, in app: XCUIApplication, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let menu = personMenu(in: app)
        XCTAssertTrue(menu.appears(within: 10), "the person menu shows", file: file, line: line)
        menu.click()
        app.popovers.buttons["Add a Person…"].click()
        XCTAssertTrue(
            app.sheets.textFields.firstMatch.appears(within: 10),
            "Add a Person asks for a name", file: file, line: line)
        app.sheets.textFields.firstMatch.click()
        app.typeText(name)
        app.sheets.buttons["Add"].click()
        waitUntil(menu, reads: "Who's practicing: \(name)", file: file, line: line)
    }

    /// The speed trainer's count of clean runs in a row, read as `start`.
    @MainActor
    func count(beginning start: String, in window: XCUIElement) -> XCUIElement {
        window.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", start, start)
        ).firstMatch
    }

    /// Waits until `menu` names who's practicing as `label`. A failure
    /// names the label, at the caller's `file` and `line`.
    @MainActor
    func waitUntil(
        _ menu: XCUIElement, reads label: String, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertTrue(
            menu.satisfies(within: 10) { $0.label == label },
            "the person menu reads \"\(label)\"", file: file, line: line)
    }

    /// Waits until `menu` says a session holds who's practicing, in words
    /// containing `held`, or, with nil, that nothing holds it. A failure
    /// names what was waited for, at the caller's `file` and `line`.
    @MainActor
    func waitUntil(
        _ menu: XCUIElement, saysHeld held: String?, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertTrue(
            menu.satisfies(within: 10) { shown in
                let says = shown.value as? String ?? ""
                return held.map { says.contains($0) } ?? !says.contains("session")
            },
            held.map { "the person menu says \"\($0)\"" }
                ?? "the person menu says nothing holds who's practicing",
            file: file, line: line)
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
        XCTAssertTrue(back.appears(within: 10))
        let front = app.windows.element(boundBy: 0)
        // Settled on Today, shown once the window has read the songs: a
        // popover opened while it redraws to show them can close at once.
        XCTAssertTrue(
            front.staticTexts["How long do you plan to practice?"].appears(within: 10))
        return (front, back)
    }

    /// Brings windows forward by ⌘`, which cycles them without a menu
    /// (the Window menu's items move as a song plays), until `ready`: a
    /// click on a window behind only brings it forward, and one on a
    /// control another window covers lands on that window. Each ⌘` is
    /// waited out until the window in front changes, or `ready`.
    @MainActor
    func bringForward(in app: XCUIApplication, until ready: () -> Bool) {
        let front = app.windows.element(boundBy: 0)
        // Once round every window, the Review window among them, which
        // isn't one of `app.windows`.
        for _ in 0...app.windows.count where !ready() {
            let before = front.identifier
            app.typeKey("`", modifierFlags: .command)
            // Not failing here: with more windows, the next may be another.
            _ = eventually(within: 1, for: "another window in front") {
                ready() || front.identifier != before
            }
        }
        XCTAssertTrue(ready(), "the window wanted is in front")
    }

    /// A second window in front, on Today, for a session; the first stays
    /// on Journal, so the session's steps find only the new window's Today.
    @MainActor
    func openSessionWindow(
        in app: XCUIApplication
    ) -> (front: XCUIElement, back: XCUIElement) {
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Journal"].click()
        return openSecondWindow(in: app)
    }

    /// Whether the song's time line comes to end with `text` within ten
    /// seconds: "0 min practiced, 1 min just playing".
    @MainActor
    func time(reading text: String, in app: XCUIApplication) -> Bool {
        let line = app.staticTexts.matching(
            NSPredicate(format: "label ENDSWITH %@ OR value ENDSWITH %@", text, text))
        return line.firstMatch.appears(within: 10)
    }
}
