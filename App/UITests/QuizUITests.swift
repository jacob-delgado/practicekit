import XCTest

/// Learn → Daily Quiz: ten questions once a day.
final class QuizUITests: UITestCase {
    @MainActor
    private func openQuiz(
        _ library: FixtureLibrary = FixtureLibrary(songs: ["Song A"])
    ) -> XCUIApplication {
        let app = library.launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Daily Quiz"].click()
        XCTAssertTrue(app.buttons["Start Today's Quiz"].appears(within: 5))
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

    /// Three questions answered right each wait for Next, their answers
    /// shown; then a miss shows the answer and why, and Return goes on.
    /// Along the way, the miss is answered from the Answer menu, which
    /// holds each choice under its key.
    @MainActor
    func testAnAnswerWaitsForNextAndAMissShowsWhy() throws {
        // Arrange: Return starts the quiz
        let app = openQuiz()
        app.typeKey(.return, modifierFlags: [])
        // A UI test's: QuizRunTests.nextWaitsForAnAnswer pins the run's
        // rule, but no unit test sees an app timer move the quiz on.
        for _ in 0..<3 {
            let right = app.buttons["quiz-right-choice"]
            XCTAssertTrue(right.appears(within: 5))
            let shown = app.staticTexts.matching(
                NSPredicate(format: "value BEGINSWITH 'Question ' OR label BEGINSWITH 'Question '")
            ).firstMatch
            // "Question 1 of 10", its label or its value as macOS reports it
            let question = shown.label.isEmpty ? shown.value as? String ?? "" : shown.label
            XCTAssertTrue(question.hasPrefix("Question "))

            // Act: answered right
            right.click()

            // Assert: the same question, its answer shown, for two seconds
            // and on until Next
            let same = app.staticTexts.matching(
                NSPredicate(format: "value == %@ OR label == %@", question, question)
            ).firstMatch
            XCTAssertTrue(same.stays(for: 2))
            XCTAssertTrue(app.buttons["Next Question"].exists)
            app.buttons["Next Question"].click()
        }
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "value == 'Question 4 of 10' OR label == 'Question 4 of 10'")
            )
            .firstMatch.appears(within: 5))
        XCTAssertTrue(wrongChoice(app).appears(within: 5))
        let wrong = wrongChoice(app).label
        let answerMenu = app.menuBars.menuBarItems["Answer"]

        // Act: the fourth missed, from the Answer menu
        answerMenu.click()
        let item = answerMenu.menuItems[wrong]
        XCTAssertTrue(item.appears(within: 5), "the choice \(wrong), in the Answer menu")
        XCTAssertTrue(item.isEnabled, "the choice \(wrong), offered while it can be answered")
        item.click()

        // Assert: the answer, why, and on to the next by Return
        let missed = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Not quite' OR value BEGINSWITH 'Not quite'"))
        XCTAssertTrue(missed.firstMatch.appears(within: 5))
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "value == 'Question 5 of 10' OR label == 'Question 5 of 10'")
            )
            .firstMatch.appears(within: 5))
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
            XCTAssertTrue(right.appears(within: 5))
            right.click()
            app.typeKey(.return, modifierFlags: [])
        }

        // Assert: the results, and no second go today
        XCTAssertTrue(app.staticTexts["10 of 10 right"].appears(within: 5))
        app.outlines["Songs"].staticTexts["Theory and Cards"].click()
        app.outlines["Songs"].staticTexts["Daily Quiz"].click()
        try skipIfTheDayEnded(since: began)
        XCTAssertTrue(app.staticTexts["10 of 10 right"].appears(within: 5))
        XCTAssertFalse(app.buttons["Start Today's Quiz"].exists)
    }

    @MainActor
    func testTheStartSaysAQuestionNotAnsweredCountsAsMissed() throws {
        // Act
        let app = openQuiz()

        // Assert: said before the quiz uses up the day, in American
        // English ("one go" is British), and not as an exam's "one try"
        let rule = app.staticTexts.matching(
            NSPredicate(
                format: "value CONTAINS %@", "question you haven't answered counts as missed"))
        XCTAssertTrue(rule.firstMatch.exists, "the start says a question not answered is missed")
        let words = rule.firstMatch.value as? String ?? ""
        XCTAssertTrue(words.hasPrefix("One quiz a day."), words)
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
        XCTAssertTrue(badge.firstMatch.appears(within: 5))
    }

    /// A chord box is a picture VoiceOver reads by its frets, which the
    /// audit passes. Along the way, a miss marks two choices, the right
    /// one and the one chosen, each said with its mark; short as a
    /// chord's name is, each passes the audit, which measures an
    /// element's whole frame.
    @MainActor
    func testAChordBoxIsAPictureNamedByItsFrets() throws {
        // Arrange: a quiz of chord boxes, which a day's quiz shows now and then
        var library = FixtureLibrary(songs: ["Song A"])
        library.quizShowsChordBoxes = true
        let app = openQuiz(library)

        // Act: start
        app.buttons["Start Today's Quiz"].click()

        // Assert: an image VoiceOver reads by its frets, which the audit passes
        let box = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Chord box: '"))
            .firstMatch
        XCTAssertTrue(box.appears(within: 5))
        try app.auditAccessibility()

        // Act: miss it
        wrongChoice(app).click()

        // Assert: the right answer and the one chosen, a chord's name
        // each, said with their marks, which the audit passes
        XCTAssertTrue(app.buttons["Next Question"].appears(within: 5), "the miss answered")
        for mark in ["Right answer", "Your answer, not right"].map({ ", \($0)" }) {
            let marked = app.staticTexts.matching(
                NSPredicate(format: "label ENDSWITH %@ OR value ENDSWITH %@", mark, mark))
            XCTAssertTrue(marked.firstMatch.exists, "a choice said ending \"\(mark)\"")
        }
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
        XCTAssertTrue(neck.appears(within: 5))
        XCTAssertTrue(neck.label.contains("string muted"), neck.label)
        try app.auditAccessibility()
    }

    /// The start, a question and its answer pass the audit; leaving after
    /// one question ends the day's quiz, the nine not reached counted as
    /// missed and no second start offered; the results list the questions
    /// above the ratings, each said in one with its rank and topic, and a
    /// first day's charts say "Not enough yet"
    /// once a section; the results pass the audit. Along the way, the
    /// window is titled for the screen it shows.
    @MainActor
    func testLeavingAfterOneQuestionEndsTheDaysQuizAndEachStepPassesTheAudit() throws {
        // Arrange
        let began = Date.now
        let app = openQuiz()

        // Act & Assert: the start, a question, then it answered
        XCTAssertTrue(app.windows["Daily Quiz"].appears(within: 5), "the window titled Daily Quiz")
        try app.auditAccessibility()
        app.buttons["Start Today's Quiz"].click()
        XCTAssertTrue(app.buttons["quiz-right-choice"].appears(within: 5))
        try app.auditAccessibility()
        app.buttons["quiz-right-choice"].click()
        XCTAssertTrue(app.buttons["Next Question"].appears(within: 5))
        try app.auditAccessibility()

        // Act: leave after one, then back to today's results
        app.outlines["Songs"].staticTexts["Theory and Cards"].click()
        app.outlines["Songs"].staticTexts["Daily Quiz"].click()

        // Assert: said to have stopped after one, the rest not reached and
        // said to count as missed, no Start
        try skipIfTheDayEnded(since: began)
        XCTAssertTrue(
            app.staticTexts["Stopped after 1 question: 1 right"].appears(within: 5))
        let notReached = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS 'Not reached' OR value CONTAINS 'Not reached'"))
        XCTAssertTrue(notReached.firstMatch.exists)
        let missed = app.staticTexts.matching(
            NSPredicate(
                format: "value BEGINSWITH %@", "The 9 questions you didn't answer count as missed"))
        XCTAssertTrue(missed.firstMatch.exists)
        XCTAssertFalse(app.buttons["Start Today's Quiz"].exists)

        // Assert: each question one stop, said from its rank and topic,
        // its badge no stop of its own to be heard as the next one's
        let rank = "(Beginner|Developing|Intermediate|Advanced|Expert) question"
        let topic = "(Fretboard|Keys & Scales|Circle of Fifths|Chords|Ear Training)"
        let saidWhole = "(?s)\(rank), \(topic)\\. .*Not reached.*"
        let questionSaid = app.descendants(matching: .any).matching(
            NSPredicate(format: "label MATCHES %@ OR value MATCHES %@", saidWhole, saidWhole))
        XCTAssertTrue(
            questionSaid.firstMatch.exists, "a question not reached, said from its rank and topic")
        let badgeAlone = app.descendants(matching: .any).matching(
            NSPredicate(format: "label MATCHES %@ OR value MATCHES %@", rank, rank))
        XCTAssertEqual(badgeAlone.count, 0, "no question's badge said apart from it")

        // Assert: what to act on first, the ratings after
        let questions = app.staticTexts["Today's questions"]
        let ratings = app.staticTexts["Your rating in each topic"]
        XCTAssertTrue(questions.appears(within: 5))
        XCTAssertLessThan(questions.frame.minY, ratings.frame.minY)

        // Assert: one day is a single point, so no chart draws it, and each
        // section says so once (the ratings and the last 30 days), not
        // under every topic; the results audited
        let notEnough = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Not enough yet'"))
        XCTAssertEqual(notEnough.count, 2)
        XCTAssertFalse(app.descendants(matching: .any)["Chart: Fretboard rating"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["Chart: Score"].exists)
        try app.auditAccessibility()
    }
}
