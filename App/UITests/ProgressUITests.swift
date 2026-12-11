import XCTest

final class ProgressUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testWithNoPracticeYetProgressOffersToStartASession() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))

        // Act: open
        app.outlines["Songs"].staticTexts["Progress"].click()

        // Assert: one empty state in place of empty charts
        XCTAssertTrue(app.staticTexts["No Practice Yet"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Are you getting better?"].exists)
        try app.auditAccessibility()

        // Act: start
        app.buttons["Start Today's Session"].click()

        // Assert: Today, to plan it
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testProgressSaysWhenThereIsNotEnoughYetAndPassesTheAudit() throws {
        // Arrange: one short session, too little to compare
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession()
        app.finishSession()
        app.sheets.buttons["Done"].click()

        // Act
        app.outlines["Songs"].staticTexts["Progress"].click()

        // Assert: one line for when a comparison comes, not a row of "Not
        // enough yet" a measure, and the empty charts say what fills them
        XCTAssertTrue(app.staticTexts["Are you getting better?"].waitForExistence(timeout: 5))
        let tooSoon = "Too soon to compare. Practice each day and your first comparison comes"
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", tooSoon, tooSoon)
            ).firstMatch.exists, tooSoon)
        XCTAssertFalse(
            app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH 'Best clean tempo, '"))
                .firstMatch.exists)
        let fillsIt =
            "Time a minute of chord changes in a session: your best minute each day shows here."
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", fillsIt, fillsIt)
            ).firstMatch.exists, fillsIt)
        try app.auditAccessibility()
    }

    @MainActor
    func testBestCleanTempoAnswersFirst() throws {
        // Arrange: days enough to compare
        let app = FixtureLibrary(songs: ["Song A"], comparable: "Song A").launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))

        // Act
        app.outlines["Songs"].staticTexts["Progress"].click()

        // Assert: every measure, best clean tempo first and cards last
        let names = [
            "Best clean tempo", "Clean reps", "Cold runs clean", "Chord changes per minute",
            "Cards right first time",
        ]
        // Each measure reads as one text: its name, what it is built from,
        // then its verdict.
        let tops = names.map { name in
            let measure = app.staticTexts.matching(
                NSPredicate(format: "value BEGINSWITH %@", "\(name), ")
            ).firstMatch
            XCTAssertTrue(measure.waitForExistence(timeout: 5), name)
            return measure.frame.minY
        }
        XCTAssertEqual(tops, tops.sorted())
    }

    @MainActor
    func testAFinishedSessionCountsInTheTotals() throws {
        // Arrange: one short session
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.chooseSong("Song A")
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        app.finishSession()
        app.sheets.buttons["Done"].click()

        // Act
        app.outlines["Songs"].staticTexts["Progress"].click()

        // Assert
        // A total reads as its name, then the number.
        let sessions = app.staticTexts.matching(
            NSPredicate(format: "label == 'Sessions' AND value == '1'"))
        XCTAssertTrue(sessions.firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testARatedSessionShowsInHowSessionsFelt() throws {
        // Arrange: one short session, rated About Right
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.chooseSong("Song A")
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        app.finishSession()
        app.sheets.radioButtons["About Right"].click()
        app.sheets.buttons["Done"].click()

        // Act
        app.outlines["Songs"].staticTexts["Progress"].click()

        // Assert: this week's bar, one session about right, as VoiceOver
        // reads it
        XCTAssertTrue(app.staticTexts["How sessions felt"].waitForExistence(timeout: 5))
        let aboutRight = app.descendants(matching: .any).matching(
            NSPredicate(
                format:
                    "(label BEGINSWITH 'Week of ' AND label ENDSWITH ' About Right') OR (value BEGINSWITH 'Week of ' AND value ENDSWITH ' About Right')"
            ))
        XCTAssertTrue(aboutRight.firstMatch.waitForExistence(timeout: 5))
        try app.auditAccessibility()
    }

    @MainActor
    func testATimedMinuteOfChangesIsCharted() throws {
        // Arrange: a session on Song A at its chord changes step, G to D
        // drilled for a minute (two seconds under test) with 1 clean change
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.buttons["Song to work on today: none chosen"].click()
        app.sheets.staticTexts["Song A"].click()
        app.sheets.buttons["Done"].click()
        app.chooseDrill("Chord changes")
        app.descendants(matching: .any)["15 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Pause Session"].waitForExistence(timeout: 10))
        // Tune, hear it first and the cold run, then the changes, before
        // the song
        for _ in 0..<3 { app.typeKey(.rightArrow, modifierFlags: .command) }
        XCTAssertTrue(app.buttons["Add Chords…"].waitForExistence(timeout: 5))
        app.buttons["Add Chords…"].click()
        app.popovers.textFields.firstMatch.click()
        app.typeText("G D Em C\r")
        app.radioButtons["2. Practice Changes"].click()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'G to D'")).firstMatch.click()
        app.buttons["Start the Minute"].click()
        XCTAssertTrue(
            app.staticTexts["Time's up. How many clean changes?"].waitForExistence(timeout: 10))
        app.buttons["More Clean Changes"].click()
        app.buttons["Save"].click()

        // Act
        app.outlines["Songs"].staticTexts["Progress"].click()

        // Assert: the line, and its value to read
        XCTAssertTrue(
            app.descendants(matching: .any)["Chart: Chord changes per minute"]
                .waitForExistence(timeout: 10))
        try app.auditAccessibility()
    }

    @MainActor
    func testAKnownFlashCardMovesUpABox() throws {
        // Arrange: one fretboard card known in Theory and Cards
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.outlines["Songs"].staticTexts["Theory and Cards"].click()
        app.radioButtons["Fretboard"].click()
        XCTAssertTrue(app.buttons["Show Answer"].waitForExistence(timeout: 10))
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(app.buttons["I Knew It"].waitForExistence(timeout: 5))
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(app.buttons["Show Answer"].waitForExistence(timeout: 5))

        // Act
        app.outlines["Songs"].staticTexts["Progress"].click()

        // Assert: charted, the card now in the every-3-days box
        let chart = app.descendants(matching: .any)["Chart: Flash cards"]
        XCTAssertTrue(chart.waitForExistence(timeout: 10))
        XCTAssertTrue(chart.descendants(matching: .any)["Every 3 days"].exists)
        let reviews = "1 review in all; right the first time each day: 100%"
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", reviews, reviews)
            ).firstMatch.exists)
        try app.auditAccessibility()
    }

    @MainActor
    func testASongsStatusIsChartedByStage() throws {
        // Arrange: Song A set to Working On
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        let sidebar = app.outlines["Songs"]
        XCTAssertTrue(sidebar.staticTexts["Song A"].waitForExistence(timeout: 10))
        sidebar.staticTexts["Song A"].rightClick()
        app.menuItems["Working On"].click()

        // Act
        sidebar.staticTexts["Progress"].click()

        // Assert: charted at its stage
        let chart = app.descendants(matching: .any)["Chart: Songs and scales by stage"]
        XCTAssertTrue(chart.waitForExistence(timeout: 10))
        XCTAssertTrue(chart.descendants(matching: .any)["Working On"].exists)
        try app.auditAccessibility()
    }

    @MainActor
    func testPointingAtADaySaysItsMinutes() throws {
        // Arrange: one short session today, then Progress
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.chooseSong("Song A")
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        app.finishSession()
        app.sheets.buttons["Done"].click()
        app.outlines["Songs"].staticTexts["Progress"].click()
        let chart = app.descendants(matching: .any)["Chart: Minutes a day"]
        XCTAssertTrue(chart.waitForExistence(timeout: 10))

        // Act
        chart.hover()

        // Assert: today marked, with its minutes against the plan
        let note =
            "Pointed at \(Date.now.formatted(.dateTime.month().day())): 0 of 5 min planned"
        XCTAssertTrue(chart.descendants(matching: .any)[note].waitForExistence(timeout: 5), note)
    }
}
