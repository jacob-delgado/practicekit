import XCTest

final class ProgressUITests: UITestCase {
    /// Along the way, the window is titled for the page it shows.
    @MainActor
    func testWithNoPracticeYetProgressOffersToStartASession() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))

        // Act: open
        app.outlines["Songs"].staticTexts["Progress"].click()

        // Assert: one empty state in place of empty charts
        XCTAssertTrue(app.staticTexts["No Practice Yet"].appears(within: 5))
        XCTAssertFalse(app.staticTexts["Are you getting better?"].exists)
        XCTAssertTrue(app.windows["Progress"].appears(within: 5), "the window titled Progress")
        try app.auditAccessibility()

        // Act: start
        app.buttons["Start Today's Session"].click()

        // Assert: Today, to plan it
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 5))
    }

    /// Along the way, the time practiced, a summary, is spelled out, and
    /// a measure with nothing in either span says what starts it in the
    /// spans it compares, never "this week", which on the week's first
    /// day is one day.
    @MainActor
    func testBestCleanTempoAnswersFirst() throws {
        // Arrange: days enough to compare
        let app = FixtureLibrary(songs: ["Song A"], comparable: "Song A").launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))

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
            XCTAssertTrue(measure.appears(within: 5), name)
            return measure.frame.minY
        }
        XCTAssertEqual(tops, tops.sorted())

        // Assert: no change timed in either span, so what starts it, the
        // goal first, and when it compares
        let toStart =
            "To start it, time a minute of a chord change in a session, then the same change again "
            + "a week or more later."
        let changes = NSPredicate(
            format: "value BEGINSWITH %@ AND value CONTAINS %@", "Chord changes", toStart)
        XCTAssertTrue(
            app.staticTexts.matching(changes).firstMatch.exists,
            "what starts the chord changes' measure")

        // Assert: seven sessions of 15 minutes, in hours and minutes
        let practiced = app.staticTexts.matching(
            NSPredicate(format: "label == 'Practiced' AND value == '1 hour, 45 minutes'"))
        XCTAssertTrue(practiced.firstMatch.exists, "Practiced, 1 hour, 45 minutes")
    }

    /// One rated session on Progress: counted in the totals, "Too soon to
    /// compare" in place of a row of verdicts, what fills each chart, the
    /// week's bar of how it felt as VoiceOver reads it, the audit,
    /// pointing at today's minutes, and the minutes' values shown from
    /// their disclosure's title, under the title's words.
    @MainActor
    func testOneRatedSessionShowsInProgress() throws {
        // Arrange: one short session, rated About Right, too little to
        // compare
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession()
        app.finishSession()
        app.sheets.radioButtons["About Right"].click()
        app.sheets.buttons["Done"].click()

        // Act: open
        app.outlines["Songs"].staticTexts["Progress"].click()

        // Assert: counted in the totals; a total reads as its name, then
        // the number
        let sessions = app.staticTexts.matching(
            NSPredicate(format: "label == 'Sessions' AND value == '1'"))
        XCTAssertTrue(sessions.firstMatch.appears(within: 5))

        // Assert: one line for when a comparison comes, not a row of "Not
        // enough yet" a measure, and an empty chart says its range had
        // none, as the person has practiced
        XCTAssertTrue(app.staticTexts["Are you getting better?"].appears(within: 5))
        let tooSoon = "Too soon to compare. Practice each day and your first comparison comes"
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", tooSoon, tooSoon)
            ).firstMatch.exists, tooSoon)
        XCTAssertFalse(
            app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH 'Best clean tempo, '"))
                .firstMatch.exists)
        let fillsIt = "No chord changes timed in the last 30 days."
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", fillsIt, fillsIt)
            ).firstMatch.exists, fillsIt)

        // Assert: this week's bar, one session about right, as VoiceOver
        // reads it
        XCTAssertTrue(app.staticTexts["How sessions felt"].appears(within: 5))
        let aboutRight = app.descendants(matching: .any).matching(
            NSPredicate(
                format:
                    "(label BEGINSWITH 'Week of ' AND label ENDSWITH ' About Right') OR (value BEGINSWITH 'Week of ' AND value ENDSWITH ' About Right')"
            ))
        XCTAssertTrue(aboutRight.firstMatch.appears(within: 5))
        try app.auditAccessibility()

        // Act: point at the minutes a day
        let chart = app.descendants(matching: .any)["Chart: Minutes a day"]
        XCTAssertTrue(chart.appears(within: 10))
        chart.hover()

        // Assert: today marked, with its minutes against the plan
        let note =
            "Pointed at \(Date.now.formatted(.dateTime.month().day())): 0 of 5 min planned"
        XCTAssertTrue(chart.descendants(matching: .any)[note].appears(within: 5), note)

        // Act: click the title of the minutes' values, the first a chart
        // lists here, on its words, as a Mac disclosure opens from its
        // title too; the triangle's frame ends where the words do
        let page = app.scrollViews.containing(.any, identifier: "Chart: Minutes a day").firstMatch
        let values = app.disclosureTriangles["Show values"].firstMatch
        ColdRunUITests.scroll(page, toShow: values)
        values.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).click()

        // Assert: today's minutes listed where the title's words start,
        // past the arrow, which sits on the card's edge, as its heading
        let today = ColdRunUITests.text("0 of 5 min planned", in: app)
        XCTAssertTrue(today.appears(within: 5))
        let row = Self.rowStart(
            of: today, day: Date.now.formatted(.dateTime.month().day()), in: app)
        let edge = app.staticTexts["Minutes a day"].frame.minX
        XCTAssertEqual(
            row - edge, Self.disclosureTitleInset, accuracy: 3,
            "today's row at \(row), under the title's words, past the card's edge at \(edge)")
    }

    /// Where a Mac disclosure draws its title's words, past its arrow:
    /// the title isn't an element of its own, so a test can't read it.
    private static let disclosureTitleInset: CGFloat = 12

    /// Where a row of a chart's values starts: at its day, whether it
    /// reads as one element or as its day and its value.
    @MainActor
    private static func rowStart(
        of value: XCUIElement, day: String, in app: XCUIApplication
    ) -> CGFloat {
        let days = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@ OR value == %@", day, day)
        ).allElementsBoundByIndex
        let onRow = days.filter { abs($0.frame.midY - value.frame.midY) < 4 }
        return onRow.map { $0.frame.minX }.min() ?? value.frame.minX
    }

    @MainActor
    func testATimedMinuteOfChangesIsCharted() throws {
        // Arrange: a session on Song A at its chord changes step, G to D
        // drilled for a minute (two seconds under test) with 1 clean change
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.buttons["Song to work on today: none chosen"].click()
        app.sheets.staticTexts["Song A"].click()
        app.sheets.buttons["Done"].click()
        app.chooseDrill("Chord changes")
        app.descendants(matching: .any)["15 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Pause Session"].appears(within: 10))
        // Tune, hear it first and the cold run, then the changes, before
        // the song
        for _ in 0..<3 { app.typeKey(.rightArrow, modifierFlags: .command) }
        XCTAssertTrue(app.buttons["Add Chords…"].appears(within: 5))
        app.buttons["Add Chords…"].click()
        app.popovers.textFields.firstMatch.click()
        app.typeText("G D Em C\r")
        app.radioButtons["2. Practice Changes"].click()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'G to D'")).firstMatch.click()
        app.buttons["Start the Minute"].click()
        XCTAssertTrue(
            app.staticTexts["Time's up. How many clean changes?"].appears(within: 10))
        app.buttons["More Clean Changes"].click()
        app.buttons["Save"].click()

        // Act
        app.outlines["Songs"].staticTexts["Progress"].click()

        // Assert: the line, and its value to read
        XCTAssertTrue(
            app.descendants(matching: .any)["Chart: Chord changes per minute"]
                .appears(within: 10))
        try app.auditAccessibility()
    }

    @MainActor
    func testAKnownFlashCardMovesUpABox() throws {
        // Arrange: one fretboard card known in Theory and Cards
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.outlines["Songs"].staticTexts["Theory and Cards"].click()
        app.chooseDeck("Fretboard")
        XCTAssertTrue(app.buttons["Show Answer"].appears(within: 10))
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(app.buttons["I Knew It"].appears(within: 5))
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(app.buttons["Show Answer"].appears(within: 5))

        // Act
        app.outlines["Songs"].staticTexts["Progress"].click()

        // Assert: charted, the card now in the every-3-days box
        let chart = app.descendants(matching: .any)["Chart: Flash cards"]
        XCTAssertTrue(chart.appears(within: 10))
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
        XCTAssertTrue(sidebar.staticTexts["Song A"].appears(within: 10))
        sidebar.staticTexts["Song A"].rightClick()
        sidebar.menuItems["Working On"].click()

        // Act
        sidebar.staticTexts["Progress"].click()

        // Assert: charted at its stage
        let chart = app.descendants(matching: .any)["Chart: Songs and scales by stage"]
        XCTAssertTrue(chart.appears(within: 10))
        XCTAssertTrue(chart.descendants(matching: .any)["Working On"].exists)
        try app.auditAccessibility()
    }
}
