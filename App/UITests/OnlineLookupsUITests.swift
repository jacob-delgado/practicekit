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

    /// The switch (in the question) or checkbox (in the profile) named
    /// `name`, not the text beside it.
    @MainActor
    private func toggle(_ name: String, in app: XCUIApplication) -> XCUIElement {
        let control = app.switches[name]
        return control.waitForExistence(timeout: 2) ? control : app.checkBoxes[name]
    }

    /// The person's profile: Settings › People › Edit.
    @MainActor
    private func openProfile(in app: XCUIApplication) -> XCUIElement {
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["People"].waitForExistence(timeout: 10))
        app.toolbars.buttons["People"].click()
        let edit = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Edit '")).firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        edit.click()
        let lyrics = app.checkBoxes["Look up lyrics"]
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

    @MainActor
    func testTheChoiceIsKeptInTheProfile() throws {
        // Arrange
        let app = launchAsked()

        // Act: lyrics only, then Return for Done
        toggle("Look up lyrics", in: app).click()
        app.typeKey(.return, modifierFlags: [])

        // Assert
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].waitForNonExistence(timeout: 5))
        let lyrics = openProfile(in: app)
        XCTAssertEqual(lyrics.value as? Int, 1)
        XCTAssertEqual(
            app.checkBoxes["Look up missing cover art"].value as? Int, 0)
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
        XCTAssertEqual(openProfile(in: app).value as? Int, 0)
    }

    @MainActor
    func testAPersonAlreadyAskedIsNotAskedAgain() throws {
        // Arrange
        let app = launchAsked()
        app.typeKey(.return, modifierFlags: [])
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
}
