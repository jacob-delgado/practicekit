import XCTest

/// The Learn page's flash card: its decks and its keys.
final class FlashCardUITests: XCTestCase {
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
    func testAFlashCardIsAnsweredFromTheKeyboard() throws {
        // Arrange
        let app = openLearn()
        app.radioButtons["Fretboard"].click()
        XCTAssertTrue(app.buttons["Show Answer"].waitForExistence(timeout: 5))

        // Act: Return shows the answer, then Return means I knew it
        app.typeKey(.return, modifierFlags: [])
        let answered = app.buttons["I Knew It"].waitForExistence(timeout: 5)
        app.typeKey(.return, modifierFlags: [])

        // Assert: on to the next card, the one just known back in 3 days
        XCTAssertTrue(answered)
        XCTAssertTrue(app.buttons["Show Answer"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testLessonTwosIntervalCardsHaveADeck() throws {
        // Arrange
        let app = openLearn()

        // Act
        app.radioButtons["Intervals"].click()

        // Assert: by ear or by size, whichever comes first today
        let question = app.staticTexts.matching(
            NSPredicate(
                format:
                    "value == 'Which interval do you hear?' OR value BEGINSWITH 'How many semitones'"
            ))
        XCTAssertTrue(question.firstMatch.waitForExistence(timeout: 5))
    }
}
