import XCTest

/// Learn → Daily Quiz: ten questions once a day.
final class QuizUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func openQuiz(
        _ library: FixtureLibrary = FixtureLibrary(songs: ["Song A"])
    ) -> XCUIApplication {
        let app = library.launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        app.outlines["Songs"].staticTexts["Daily Quiz"].click()
        XCTAssertTrue(app.buttons["Start Today's Quiz"].waitForExistence(timeout: 5))
        return app
    }

    /// Skips what follows once the day the test `began` has ended: the app
    /// then rightly offers the next day's quiz, so "no second go today"
    /// can't be checked. A runner reaches midnight mid-test now and then.
    private func skipIfTheDayEnded(since began: Date) throws {
        try XCTSkipIf(
            !Calendar.current.isDate(began, inSameDayAs: .now),
            "The day ended mid-test, so the next day's quiz is rightly offered.")
    }

    /// A choice that is not the right one.
    @MainActor
    private func wrongChoice(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'quiz-choice-'")).firstMatch
    }

    @MainActor
    func testAMissShowsTheAnswerAndWhy() throws {
        // Arrange
        let app = openQuiz()
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(wrongChoice(app).waitForExistence(timeout: 5))

        // Act
        wrongChoice(app).click()

        // Assert: the answer, why, and on to the next by Return
        let missed = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Not quite' OR value BEGINSWITH 'Not quite'"))
        XCTAssertTrue(missed.firstMatch.waitForExistence(timeout: 5))
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "value == 'Question 2 of 10' OR label == 'Question 2 of 10'")
            )
            .firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testAnAnsweredQuestionWaitsForNext() throws {
        // Arrange
        let app = openQuiz()
        app.buttons["Start Today's Quiz"].click()
        for _ in 0..<3 {
            let right = app.buttons["quiz-right-choice"]
            XCTAssertTrue(right.waitForExistence(timeout: 5))
            let question = app.staticTexts.matching(
                NSPredicate(format: "value BEGINSWITH 'Question ' OR label BEGINSWITH 'Question '")
            ).firstMatch.label

            // Act: answer with a click, then wait
            right.click()
            sleep(2)

            // Assert: the same question, its answer shown, until Next
            let still = app.staticTexts.matching(
                NSPredicate(format: "value BEGINSWITH 'Question ' OR label BEGINSWITH 'Question '")
            ).firstMatch.label
            XCTAssertEqual(still, question)
            XCTAssertTrue(app.buttons["Next Question"].exists)
            app.buttons["Next Question"].click()
        }
    }

    @MainActor
    func testTenRightAnswersEndInTheResultsAndTheDayIsDone() throws {
        // Arrange
        let began = Date.now
        let app = openQuiz()
        app.buttons["Start Today's Quiz"].click()

        // Act: answer each right, then Return for the next
        for _ in 0..<10 {
            let right = app.buttons["quiz-right-choice"]
            XCTAssertTrue(right.waitForExistence(timeout: 5))
            right.click()
            app.typeKey(.return, modifierFlags: [])
        }

        // Assert: the results, and no second go today
        XCTAssertTrue(app.staticTexts["10 of 10 right"].waitForExistence(timeout: 5))
        app.outlines["Songs"].staticTexts["Theory and Cards"].click()
        app.outlines["Songs"].staticTexts["Daily Quiz"].click()
        try skipIfTheDayEnded(since: began)
        XCTAssertTrue(app.staticTexts["10 of 10 right"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Start Today's Quiz"].exists)
    }

    @MainActor
    func testLeavingMidQuizEndsItForTheDay() throws {
        // Arrange: one question answered
        let began = Date.now
        let app = openQuiz()
        app.buttons["Start Today's Quiz"].click()
        let right = app.buttons["quiz-right-choice"]
        XCTAssertTrue(right.waitForExistence(timeout: 5))
        right.click()

        // Act
        app.outlines["Songs"].staticTexts["Theory and Cards"].click()
        app.outlines["Songs"].staticTexts["Daily Quiz"].click()

        // Assert: said to have stopped after one, the rest not reached and
        // said to count as missed, no Start
        try skipIfTheDayEnded(since: began)
        XCTAssertTrue(
            app.staticTexts["Stopped after 1 question: 1 right"].waitForExistence(timeout: 5))
        let notReached = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS 'Not reached' OR value CONTAINS 'Not reached'"))
        XCTAssertTrue(notReached.firstMatch.exists)
        let missed = app.staticTexts.matching(
            NSPredicate(
                format: "value BEGINSWITH %@", "The 9 questions you didn't answer count as missed"))
        XCTAssertTrue(missed.firstMatch.exists)
        XCTAssertFalse(app.buttons["Start Today's Quiz"].exists)
    }

    @MainActor
    func testTheStartSaysAQuestionNotAnsweredCountsAsMissed() throws {
        // Act
        let app = openQuiz()

        // Assert: said before the quiz uses up the day
        let rule = app.staticTexts.matching(
            NSPredicate(
                format: "value CONTAINS %@", "question you haven't answered counts as missed"))
        XCTAssertTrue(rule.firstMatch.exists)
    }

    @MainActor
    func testAQuestionsBadgeSaysItIsTheQuestionsRank() throws {
        // Arrange
        let app = openQuiz()

        // Act
        app.buttons["Start Today's Quiz"].click()

        // Assert: "Beginner question", as "Beginner" alone reads as yours
        let rank = "(Beginner|Developing|Intermediate|Advanced|Expert) question"
        let badge = app.staticTexts.matching(
            NSPredicate(format: "label MATCHES %@ OR value MATCHES %@", rank, rank))
        XCTAssertTrue(badge.firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testTheResultsListTheQuestionsBeforeTheCharts() throws {
        // Arrange: a first quiz, one question answered
        let began = Date.now
        let app = openQuiz()
        app.buttons["Start Today's Quiz"].click()
        let right = app.buttons["quiz-right-choice"]
        XCTAssertTrue(right.waitForExistence(timeout: 5))
        right.click()

        // Act: leave, then back to today's results
        app.outlines["Songs"].staticTexts["Theory and Cards"].click()
        app.outlines["Songs"].staticTexts["Daily Quiz"].click()

        // Assert: what to act on first, the ratings after
        try skipIfTheDayEnded(since: began)
        let questions = app.staticTexts["Today's questions"]
        let ratings = app.staticTexts["Your rating in each topic"]
        XCTAssertTrue(questions.waitForExistence(timeout: 5))
        XCTAssertLessThan(questions.frame.minY, ratings.frame.minY)
    }

    @MainActor
    func testChartsOfAFirstQuizSayNotEnoughYet() throws {
        // Arrange: a first quiz, one question answered
        let began = Date.now
        let app = openQuiz()
        app.buttons["Start Today's Quiz"].click()
        let right = app.buttons["quiz-right-choice"]
        XCTAssertTrue(right.waitForExistence(timeout: 5))
        right.click()

        // Act: leave, then back to today's results
        app.outlines["Songs"].staticTexts["Theory and Cards"].click()
        app.outlines["Songs"].staticTexts["Daily Quiz"].click()

        // Assert: one day is a single point, so no chart draws it, and each
        // section says so once (the ratings and the last 30 days), not
        // under every topic
        try skipIfTheDayEnded(since: began)
        XCTAssertTrue(
            app.staticTexts["Stopped after 1 question: 1 right"].waitForExistence(timeout: 5))
        let notEnough = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Not enough yet'"))
        XCTAssertEqual(notEnough.count, 2)
        XCTAssertFalse(app.descendants(matching: .any)["Chart: Fretboard rating"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["Chart: Score"].exists)
        try app.auditAccessibility()
    }

    @MainActor
    func testAChordBoxIsAPictureNamedByItsFrets() throws {
        // Arrange: a quiz of chord boxes, which a day's quiz shows now and then
        var library = FixtureLibrary(songs: ["Song A"])
        library.quizShowsChordBoxes = true
        let app = openQuiz(library)

        // Act
        app.buttons["Start Today's Quiz"].click()

        // Assert: an image VoiceOver reads by its frets, which the audit passes
        let box = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Chord box: '"))
            .firstMatch
        XCTAssertTrue(box.waitForExistence(timeout: 5))
        try app.auditAccessibility()
    }

    @MainActor
    func testAChordShapeOnTheNeckNamesTheStringItMutes() throws {
        // Arrange: a quiz of chord shapes on the neck, each leaving a string
        // unplayed, which a day's quiz shows now and then
        var library = FixtureLibrary(songs: ["Song A"])
        library.quizShowsMutedChordsOnTheNeck = true
        let app = openQuiz(library)

        // Act
        app.buttons["Start Today's Quiz"].click()

        // Assert: a picture VoiceOver reads string by string, the muted one
        // named, which the audit passes
        let neck = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Neck with dots: '"))
            .firstMatch
        XCTAssertTrue(neck.waitForExistence(timeout: 5))
        XCTAssertTrue(neck.label.contains("string muted"), neck.label)
        try app.auditAccessibility()
    }

    @MainActor
    func testTheQuizPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = openQuiz()

        // Act & Assert: the start, a question, it answered, then the results
        try app.auditAccessibility()
        app.buttons["Start Today's Quiz"].click()
        XCTAssertTrue(app.buttons["quiz-right-choice"].waitForExistence(timeout: 5))
        try app.auditAccessibility()
        app.buttons["quiz-right-choice"].click()
        XCTAssertTrue(app.buttons["Next Question"].waitForExistence(timeout: 5))
        try app.auditAccessibility()
        app.outlines["Songs"].staticTexts["Theory and Cards"].click()
        app.outlines["Songs"].staticTexts["Daily Quiz"].click()
        XCTAssertTrue(
            app.staticTexts["Stopped after 1 question: 1 right"].waitForExistence(timeout: 5))
        try app.auditAccessibility()
    }
}
