import XCTest

final class OnlineLookupsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Launches as a person who hasn't been asked yet.
    @MainActor
    private func launchAsked() -> XCUIApplication {
        var library = FixtureLibrary(songs: ["Song A"])
        library.asksAboutOnlineLookups = true
        let app = library.launch()
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].waitForExistence(timeout: 10))
        return app
    }

    /// The switch (in the question) or checkbox (in Settings) named `name`,
    /// not the text beside it.
    @MainActor
    private func toggle(_ name: String, in app: XCUIApplication) -> XCUIElement {
        let control = app.switches[name]
        return control.waitForExistence(timeout: 2) ? control : app.checkBoxes[name]
    }

    /// Settings › General's lyrics switch, for the person practicing.
    @MainActor
    private func openGeneralSettings(in app: XCUIApplication) -> XCUIElement {
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["General"].waitForExistence(timeout: 10))
        app.toolbars.buttons["General"].click()
        let lyrics = toggle("Look up lyrics", in: app)
        XCTAssertTrue(lyrics.waitForExistence(timeout: 5))
        return lyrics
    }

    @MainActor
    func testTheFirstUseAsksWithBothOffAndPassesTheAudit() throws {
        // Act
        let app = launchAsked()

        // Assert: names each source; nothing is on until they say so
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "value CONTAINS 'itunes.apple.com'"))
                .firstMatch.exists)
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "value CONTAINS 'lrclib.net'"))
                .firstMatch.exists)
        let art = toggle("Look up missing cover art", in: app)
        let lyrics = toggle("Look up lyrics", in: app)
        XCTAssertEqual(art.value as? Int, 0)
        XCTAssertEqual(lyrics.value as? Int, 0)
        try app.auditAccessibility()
    }

    /// The way out says what it keeps: "Not Now" read as asking again
    /// later, which it never does.
    @MainActor
    func testLeaveBothOffKeepsBothOffInSettings() throws {
        // Arrange
        let app = launchAsked()

        // Act
        app.buttons["Leave Both Off"].click()

        // Assert
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(openGeneralSettings(in: app).value as? Int, 0)
        XCTAssertEqual(toggle("Look up missing cover art", in: app).value as? Int, 0)
    }

    @MainActor
    func testWithBothOffReturnTurnsBothOn() throws {
        // Arrange
        let app = launchAsked()
        let offered = app.buttons["Turn On Both"].exists

        // Act
        app.typeKey(.return, modifierFlags: [])

        // Assert
        XCTAssertTrue(offered)
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(openGeneralSettings(in: app).value as? Int, 1)
        XCTAssertEqual(toggle("Look up missing cover art", in: app).value as? Int, 1)
    }

    @MainActor
    func testReturnKeepsBothOffOnceASwitchWasTurnedOff() throws {
        // Arrange: cover art turned on, then off again
        let app = launchAsked()
        toggle("Look up missing cover art", in: app).click()
        toggle("Look up missing cover art", in: app).click()

        // Act
        app.typeKey(.return, modifierFlags: [])

        // Assert
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(openGeneralSettings(in: app).value as? Int, 0)
        XCTAssertEqual(toggle("Look up missing cover art", in: app).value as? Int, 0)
    }

    @MainActor
    func testTheChoiceIsKeptInGeneralSettings() throws {
        // Arrange
        let app = launchAsked()

        // Act: lyrics only, then Return for Turn On
        toggle("Look up lyrics", in: app).click()
        app.typeKey(.return, modifierFlags: [])

        // Assert
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].waitForNonExistence(timeout: 5))
        let lyrics = openGeneralSettings(in: app)
        XCTAssertEqual(lyrics.value as? Int, 1)
        XCTAssertEqual(toggle("Look up missing cover art", in: app).value as? Int, 0)
    }

    @MainActor
    func testEscapeMeansNo() throws {
        // Arrange
        let app = launchAsked()
        toggle("Look up lyrics", in: app).click()

        // Act
        app.typeKey(.escape, modifierFlags: [])

        // Assert: closed, and nothing looked up
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].waitForNonExistence(timeout: 5))
        XCTAssertEqual(openGeneralSettings(in: app).value as? Int, 0)
    }

    @MainActor
    func testAPersonAlreadyAskedIsNotAskedAgain() throws {
        // Arrange
        let app = launchAsked()
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].waitForNonExistence(timeout: 5))

        // Act: someone else practicing, then back
        app.typeKey(",", modifierFlags: .command)
        app.toolbars.buttons["People"].click()
        app.buttons["Add Person…"].click()
        app.typeText("Alex")
        app.typeKey(.return, modifierFlags: [])

        // Assert: Alex, new here, is asked
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testAQuestionAnsweredInOneWindowClosesInTheOther() throws {
        // Arrange: Alex, added in a second window, is asked in both
        let app = launchAsked()
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].waitForNonExistence(timeout: 5))
        app.typeKey("n", modifierFlags: .command)
        let back = app.windows.element(boundBy: 1)
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        let front = app.windows.element(boundBy: 0)
        let menu = front.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Who's practicing: ")).firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.click()
        app.popovers.buttons["Add a Person…"].click()
        app.sheets.textFields.firstMatch.click()
        app.typeText("Alex")
        app.sheets.buttons["Add"].click()
        XCTAssertTrue(front.staticTexts["Look Things Up Online?"].waitForExistence(timeout: 10))
        XCTAssertTrue(back.staticTexts["Look Things Up Online?"].waitForExistence(timeout: 10))

        // Act: answered in the new window
        app.typeKey(.escape, modifierFlags: [])

        // Assert: the first window asks no more
        XCTAssertTrue(back.staticTexts["Look Things Up Online?"].waitForNonExistence(timeout: 10))
    }

    @MainActor
    func testSomeoneRemovedIsNotAskedAgainInAnyWindow() throws {
        // Arrange: Alex, added in a second window, answers there, which
        // closes the question in the first
        let app = launchAsked()
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].waitForNonExistence(timeout: 5))
        app.typeKey("n", modifierFlags: .command)
        let back = app.windows.element(boundBy: 1)
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        let menu = app.windows.element(boundBy: 0).descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Who's practicing: ")).firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.click()
        app.popovers.buttons["Add a Person…"].click()
        app.sheets.textFields.firstMatch.click()
        app.typeText("Alex")
        app.sheets.buttons["Add"].click()
        XCTAssertTrue(back.staticTexts["Look Things Up Online?"].waitForExistence(timeout: 10))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].waitForNonExistence(timeout: 10))

        // Act: Alex removed in Settings
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["People"].waitForExistence(timeout: 10))
        app.toolbars.buttons["People"].click()
        app.buttons["Remove Alex"].click()
        app.sheets.buttons["Remove Alex"].firstMatch.click()
        XCTAssertTrue(app.buttons["Edit Alex"].waitForNonExistence(timeout: 10))

        // Assert: no window asks about Alex again
        XCTAssertFalse(app.staticTexts["Look Things Up Online?"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testGeneralSettingsFollowThePersonPracticing() throws {
        // Arrange: the first person turns lyrics on; Alex, added, says Not
        // Now; Settings shows Alex's
        let app = launchAsked()
        toggle("Look up lyrics", in: app).click()
        app.typeKey(.return, modifierFlags: [])
        let menu = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Who's practicing: ")).firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        let first = menu.label.replacingOccurrences(of: "Who's practicing: ", with: "")
        menu.click()
        app.popovers.buttons["Add a Person…"].click()
        app.sheets.textFields.firstMatch.click()
        app.typeText("Alex")
        app.buttons["Add"].click()
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].waitForExistence(timeout: 10))
        app.typeKey(.escape, modifierFlags: [])
        let lyrics = openGeneralSettings(in: app)
        XCTAssertEqual(lyrics.value as? Int, 0)
        let forAlex = shows(header: "Online, for Alex", in: app)

        // Act: the first person chosen again in the main window
        menu.click()
        app.popovers.buttons[first].click()

        // Assert: Settings shows theirs, and names whose it is
        XCTAssertTrue(forAlex)
        expectation(for: NSPredicate(format: "value == 1"), evaluatedWith: lyrics)
        waitForExpectations(timeout: 10)
        XCTAssertTrue(shows(header: "Online, for \(first)", in: app))
    }

    /// Whether Settings › General shows the header `text` within five
    /// seconds, read as its label or its value. Counted afresh each time:
    /// `waitForExistence` kept reading a section header's old words.
    @MainActor
    private func shows(header text: String, in app: XCUIApplication) -> Bool {
        let headers = app.staticTexts.matching(
            NSPredicate(format: "label == %@ OR value == %@", text, text))
        let shown = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "count > 0"), object: headers)
        return XCTWaiter.wait(for: [shown], timeout: 5) == .completed
    }
}
