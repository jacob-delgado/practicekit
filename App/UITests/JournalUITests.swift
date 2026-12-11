import XCTest

final class JournalUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Practices one short session, rated Good with a note, and opens the
    /// journal.
    @MainActor
    private func practiceThenOpenJournal() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.chooseSong("Song A")
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Clean"].waitForExistence(timeout: 10))
        app.buttons["Clean"].click()
        app.typeKey(.return, modifierFlags: [])
        app.typeKey(.delete, modifierFlags: [])
        app.finishSession()
        app.sheets.radioButtons["About Right"].click()
        app.sheets.buttons["Add a Note…"].click()
        XCTAssertTrue(app.sheets.textFields.firstMatch.waitForExistence(timeout: 5))
        app.typeText("Chorus change still slow")
        app.sheets.buttons["Done"].click()
        app.outlines["Songs"].staticTexts["Journal"].click()
        XCTAssertTrue(app.staticTexts["Days"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    func testAPracticedDayOpensToItsSession() throws {
        // Arrange
        let app = practiceThenOpenJournal()

        // Act
        app.buttons["Expand All"].click()

        // Assert
        // The clean rep's tempo, when the song's is known, sits between.
        let step = app.staticTexts.matching(
            NSPredicate(
                format:
                    "(label BEGINSWITH %@ AND label ENDSWITH %@) OR (value BEGINSWITH %@ AND value ENDSWITH %@)",
                "Song, Song A: cold run clean; 1 clean", ", 1 miss",
                "Song, Song A: cold run clean; 1 clean", ", 1 miss"))
        XCTAssertTrue(step.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["“Chorus change still slow”"].exists)
        XCTAssertTrue(app.staticTexts["Week 1 of 12, block 1"].exists)
        // The day's row says practiced against planned, and how it felt
        let row = app.staticTexts.matching(
            NSPredicate(
                format:
                    "label ENDSWITH 'of 5 min · 1 clean, 1 miss' OR value ENDSWITH 'of 5 min · 1 clean, 1 miss'"
            ))
        XCTAssertTrue(row.firstMatch.exists)
        // At the song's last tempo when it has one
        let felt = app.staticTexts.matching(
            NSPredicate(
                format:
                    "label CONTAINS ' · felt about right' OR value CONTAINS ' · felt about right'"))
        XCTAssertTrue(felt.firstMatch.exists)
    }

    @MainActor
    func testALaterSittingsFirstRunIsMarked() throws {
        // Arrange: two sittings on Song A, each run clean
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        for _ in 0..<2 {
            app.startSession()
            XCTAssertTrue(app.buttons["Clean"].waitForExistence(timeout: 10))
            app.buttons["Clean"].click()
            app.stopSession()
            app.sheets.buttons["Done"].click()
        }
        app.outlines["Songs"].staticTexts["Journal"].click()
        XCTAssertTrue(app.staticTexts["Days"].waitForExistence(timeout: 10))

        // Act
        app.buttons["Expand All"].click()

        // Assert: the first sitting's cold run, then the second's first run
        for run in ["cold run clean", "first run clean; 1 clean"] {
            let line = "Song, Song A: \(run)"
            let step = app.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", line, line))
            XCTAssertTrue(step.firstMatch.waitForExistence(timeout: 5), run)
        }
    }

    @MainActor
    func testAJournalThatCantOpenSaysNothingIsBeingSaved() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.journalWontOpen = true

        // Act
        let app = library.launch()

        // Assert: said in the window, with the way to another folder
        let problem = app.groups["Library problem"]
        XCTAssertTrue(problem.waitForExistence(timeout: 10))
        let said = problem.staticTexts.matching(
            NSPredicate(
                format: "label BEGINSWITH %@ OR value BEGINSWITH %@",
                "Your practice journal couldn't be opened",
                "Your practice journal couldn't be opened")
        ).firstMatch
        XCTAssertTrue(said.exists)
        XCTAssertFalse(problem.buttons["Dismiss"].exists, "nothing is saved until it opens")
        try app.auditAccessibility()

        // Act: the way to another folder
        problem.buttons["Choose Library Folder…"].click()

        // Assert: Settings, on the library's pane
        XCTAssertTrue(app.windows["Library"].waitForExistence(timeout: 10))
    }

    /// Today is marked, as a calendar marks it, and the days still to come
    /// aren't drawn as days without practice.
    @MainActor
    func testTheCalendarMarksTodayAndLeavesTheDaysToComeBlank() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))

        // Act
        app.outlines["Songs"].staticTexts["Journal"].click()

        // Assert
        let today = Date.now.formatted(.dateTime.month(.wide).day())
        XCTAssertTrue(
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Today, \(today):"))
                .firstMatch.waitForExistence(timeout: 10))
        let calendar = Calendar.current
        let isTheMonthsLastDay =
            calendar.component(.day, from: .now)
            == calendar.range(of: .day, in: .month, for: .now)?.count
        XCTAssertTrue(
            isTheMonthsLastDay
                || app.buttons.matching(NSPredicate(format: "label ENDSWITH ': still to come'"))
                    .firstMatch.exists
        )
    }

    @MainActor
    func testTheJournalPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = practiceThenOpenJournal()
        app.buttons["Expand All"].click()

        // Act & Assert
        try app.auditAccessibility()
    }

    @MainActor
    func testClickingADayWithPracticeOpensIt() throws {
        // Arrange: one finished session today, its day collapsed
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.chooseSong("Song A")
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        app.finishSession()
        app.sheets.buttons["Done"].click()
        app.outlines["Songs"].staticTexts["Journal"].click()
        let today = Date.now.formatted(.dateTime.month(.wide).day())
        let cell = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Today, \(today):")
        ).firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 10))
        if app.buttons["Collapse All"].exists { app.buttons["Collapse All"].click() }

        // Act
        cell.click()

        // Assert: the day opens, and clicking did not mark a lesson
        let opened = app.disclosureTriangles.matching(NSPredicate(format: "value == 1")).firstMatch
        XCTAssertTrue(opened.waitForExistence(timeout: 5))
        XCTAssertFalse(cell.label.hasSuffix("lesson day"))
    }

    @MainActor
    func testWhyTheCoachOfferedHelpIsKeptWithWhatWasTried() throws {
        // Arrange: three misses bring help; one suggestion is tried
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.chooseSong("Song A")
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 10))
        app.buttons["Miss"].click()  // the cold run
        for _ in 0..<3 { app.typeKey(.delete, modifierFlags: []) }
        XCTAssertTrue(app.staticTexts["Three misses in a row"].waitForExistence(timeout: 5))
        let tryThis = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Try: '"))
            .firstMatch
        let suggestion = String(tryThis.label.dropFirst("Try: ".count))
        tryThis.click()
        app.buttons["Got It"].click()
        app.finishSession()
        app.sheets.radioButtons["About Right"].click()
        app.sheets.buttons["Done"].click()

        // Act
        app.outlines["Songs"].staticTexts["Journal"].click()
        XCTAssertTrue(app.staticTexts["Days"].waitForExistence(timeout: 10))
        app.buttons["Expand All"].click()

        // Assert
        let line = "Help: Three misses in a row. Tried: \(suggestion)"
        XCTAssertTrue(
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "label == %@ OR value == %@", line, line))
                .firstMatch.waitForExistence(timeout: 5), line)
    }

    @MainActor
    func testTheBlockShowsThisWeeksPractice() throws {
        // Arrange: a short session today
        let app = practiceThenOpenJournal()

        // Act: to the top of the journal, where the block is
        app.typeKey(.home, modifierFlags: [])

        // Assert: week 1 of 12 is this week, with one short day and six to
        // come, its song new; week 12 all to come
        let block = app.descendants(matching: .any)["Block"]
        XCTAssertTrue(block.waitForExistence(timeout: 5))
        let week = { (text: String) in
            block.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", text, text)
            ).firstMatch
        }
        XCTAssertTrue(
            week(
                "Week 1, this week: 0 full days, 1 short day, 6 days to come, song Song A, new this week"
            ).exists)
        XCTAssertTrue(week("Week 12: to come").exists)
        try app.auditAccessibility()
    }
}
