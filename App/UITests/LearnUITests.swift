import XCTest

final class LearnUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func openLearn() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        app.outlines["Songs"].staticTexts["Theory and Cards"].click()
        XCTAssertTrue(app.staticTexts["Theory and Cards"].waitForExistence(timeout: 5))
        return app
    }

    @MainActor
    func testChoosingAKeyShowsItsChords() throws {
        // Arrange
        let app = openLearn()

        // Act
        app.buttons["D major"].click()

        // Assert: D major's chords, with C♯dim as its seventh
        XCTAssertTrue(app.buttons["vii°: C♯dim"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["IV: G"].exists)
    }

    @MainActor
    func testFSharpIsAlsoGFlatAndItsFifthIsCSharp() throws {
        // Arrange
        let app = openLearn()
        let fSharp = app.buttons["F♯ major, also written G♭ major"]
        XCTAssertTrue(fSharp.waitForExistence(timeout: 5))

        // Act
        fSharp.click()

        // Assert: a fifth above F♯ is C♯, which the circle writes as D♭
        let neighbors = app.staticTexts.matching(
            NSPredicate(
                format:
                    "value CONTAINS 'C♯ major (the same notes as D♭ major)' OR label CONTAINS 'C♯ major (the same notes as D♭ major)'"
            ))
        XCTAssertTrue(neighbors.firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testAFlashCardIsAnsweredFromTheKeyboard() throws {
        // Arrange
        let app = openLearn()
        app.radioButtons["Fretboard"].click()
        XCTAssertTrue(app.buttons["Show Answer"].waitForExistence(timeout: 5))

        // Act: Return shows the answer, then Return means I knew it
        app.typeKey(.return, modifierFlags: [])
        let answered = app.buttons["I Knew It"].waitForExistence(timeout: 5)
        app.typeKey(.return, modifierFlags: [])

        // Assert: on to the next card, box 2 for the one just known
        XCTAssertTrue(answered)
        XCTAssertTrue(app.buttons["Show Answer"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testTheLearnPagePassesTheAccessibilityAudit() throws {
        // Arrange
        let app = openLearn()

        // Act & Assert
        let screenshot = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        screenshot.name = "learn"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        try app.auditAccessibility()
    }

    @MainActor
    func testASongsKeyOpensInTheoryAndCards() throws {
        // Arrange: the long song, guessed to be in A minor
        let app = FixtureLibrary(songs: ["Song Long"]).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        app.outlines["Songs"].staticTexts["Song Long"].click()
        // A link, as it goes somewhere.
        let learn = app.links["Learn This Key"]
        XCTAssertTrue(learn.waitForExistence(timeout: 30))

        // Act
        learn.click()

        // Assert: its relative major, C, chosen on the circle
        XCTAssertTrue(app.staticTexts["Theory and Cards"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["C major on the neck"].waitForExistence(timeout: 5))
        // And the song is listed under its key, a link back to it
        XCTAssertTrue(app.staticTexts["Your songs in this key"].waitForExistence(timeout: 5))
        app.links["Song Long"].click()
        XCTAssertTrue(app.links["Learn This Key"].waitForExistence(timeout: 30))
    }
}
