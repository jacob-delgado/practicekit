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
        XCTAssertTrue(app.buttons["It Was Clean"].waitForExistence(timeout: 10))
        app.buttons["It Was Clean"].click()
        app.typeKey(.return, modifierFlags: [])
        app.typeKey(.delete, modifierFlags: [])
        app.finishSession()
        app.sheets.buttons["Good: the session"].click()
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
                "Song, Song A: 1 clean", ", 1 missed", "Song, Song A: 1 clean", ", 1 missed"))
        XCTAssertTrue(step.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["“Chorus change still slow”"].exists)
        XCTAssertTrue(app.staticTexts["Week 1 of 12, block 1"].exists)
        // The day's row says practiced against planned, and how it felt
        let row = app.staticTexts.matching(
            NSPredicate(
                format:
                    "label ENDSWITH 'of 5 min, 1 clean, 1 missed' OR value ENDSWITH 'of 5 min, 1 clean, 1 missed'"
            ))
        XCTAssertTrue(row.firstMatch.exists)
        let felt = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Felt good.' OR value BEGINSWITH 'Felt good.'"))
        XCTAssertTrue(felt.firstMatch.exists)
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

    @MainActor
    func testTheJournalPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = practiceThenOpenJournal()
        app.buttons["Expand All"].click()

        // Act & Assert
        try app.auditAccessibility()
    }

    @MainActor
    func testALessonDayIsMarkedAndRatedAfterPractice() throws {
        // Arrange: mark today a lesson day in the journal
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        app.outlines["Songs"].staticTexts["Journal"].click()
        let today = Date.now.formatted(.dateTime.month(.wide).day())
        let cell = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(today):"))
            .firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 10))
        cell.rightClick()
        app.menuItems["Mark as Lesson Day"].click()
        let marked = cell.label.hasSuffix("lesson day")

        // Act: practice Song A, then finish
        app.outlines["Songs"].staticTexts["Today"].click()
        app.buttons["Song to work on today: none chosen"].click()
        app.sheets.staticTexts["Song A"].click()
        app.sheets.buttons["Done"].click()
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        app.finishSession()

        // Assert: the session, the song and the lesson are each rated
        XCTAssertTrue(marked, "the day is marked a lesson day")
        XCTAssertTrue(app.sheets.staticTexts["How was the lesson?"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.sheets.staticTexts["How did Song A go?"].exists)
        try app.auditAccessibility()
        app.sheets.buttons["Good: the lesson"].click()
        app.sheets.buttons["OK: Song A"].click()
        app.sheets.buttons["Done"].click()
    }

    @MainActor
    func testAnOpenDayIsMarkedAsALessonDay() throws {
        // Arrange: one finished session today, its day open in the journal
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession()
        app.finishSession()
        app.sheets.buttons["Done"].click()
        app.outlines["Songs"].staticTexts["Journal"].click()
        XCTAssertTrue(app.buttons["Expand All"].waitForExistence(timeout: 10))
        app.buttons["Expand All"].click()
        let mark = app.buttons["Mark as Lesson Day"]
        XCTAssertTrue(mark.waitForExistence(timeout: 5))

        // Act
        mark.click()

        // Assert: the day is a lesson day, and can be unmarked
        let today = Date.now.formatted(.dateTime.month(.wide).day())
        let cell = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(today):"))
            .firstMatch
        XCTAssertTrue(app.buttons["Unmark Lesson Day"].waitForExistence(timeout: 5))
        XCTAssertTrue(cell.label.hasSuffix("lesson day"), cell.label)
    }

    @MainActor
    func testTheSessionMenuMarksTodayAsALessonDay() throws {
        // Arrange: Today
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))

        // Act
        app.menuBars.menuBarItems["Session"].click()
        app.menuItems["Mark Today as a Lesson Day"].click()

        // Assert: the week shows today's lesson, and the menu can undo it
        let weekday = Date.now.formatted(.dateTime.weekday(.wide))
        let day = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "value BEGINSWITH %@ AND value ENDSWITH %@", "\(weekday):", "lesson day"))
        XCTAssertTrue(day.firstMatch.waitForExistence(timeout: 5))
        app.menuBars.menuBarItems["Session"].click()
        XCTAssertTrue(app.menuItems["Unmark Today as a Lesson Day"].exists)
        app.typeKey(.escape, modifierFlags: [])
    }

    @MainActor
    func testTheBlockReadsTheSongPracticedMostAndItsBestTempo() throws {
        // Arrange: a session on Song 120 at full speed, two clean reps
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession("5 min", song: "Song 120")
        XCTAssertTrue(app.buttons["It Was Clean"].waitForExistence(timeout: 10))
        app.buttons["It Was Clean"].click()
        app.typeKey(.return, modifierFlags: [])
        app.finishSession()
        app.sheets.buttons["Done"].click()

        // Act
        app.outlines["Songs"].staticTexts["Journal"].click()

        // Assert: this week names its song and best tempo, and no scale
        let week = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Week 1, this week:'")
        ).firstMatch
        XCTAssertTrue(week.waitForExistence(timeout: 10))
        let said = week.value as? String ?? ""
        XCTAssertTrue(said.hasSuffix("song Song 120: best 120 of 120 BPM"), said)
        XCTAssertFalse(said.contains("scale"), said)
    }

    @MainActor
    func testTheBlockReadsTheScaleWorkedOnAndItsGatePartsPassed() throws {
        // Arrange: a session of the path's first scale alone
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: nil, drills: ["Scale"])
        app.finishSession()
        app.sheets.buttons["Done"].click()

        // Act
        app.outlines["Songs"].staticTexts["Journal"].click()

        // Assert: this week names the scale and how much of its gate passed
        let week = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Week 1, this week:'")
        ).firstMatch
        XCTAssertTrue(week.waitForExistence(timeout: 10))
        let said = week.value as? String ?? ""
        XCTAssertTrue(
            said.hasSuffix("scale A minor pentatonic in position 1: 0 of 3 gate parts passed"),
            said)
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
        let cell = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(today):"))
            .firstMatch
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
        XCTAssertTrue(app.buttons["It Wasn't"].waitForExistence(timeout: 10))
        app.buttons["It Wasn't"].click()  // the cold run
        for _ in 0..<3 { app.typeKey(.delete, modifierFlags: []) }
        XCTAssertTrue(app.staticTexts["Three misses in a row"].waitForExistence(timeout: 5))
        let tryThis = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Try: '"))
            .firstMatch
        let suggestion = String(tryThis.label.dropFirst("Try: ".count))
        tryThis.click()
        app.buttons["Got it"].click()
        app.finishSession()
        app.sheets.buttons["OK: the session"].click()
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

        // Assert: week 1 of 12 is this week, with one short day
        let block = app.descendants(matching: .any)["Block"]
        XCTAssertTrue(block.waitForExistence(timeout: 5))
        let week = { (text: String) in
            block.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", text, text)
            ).firstMatch
        }
        XCTAssertTrue(week("Week 1, this week: 0 full days, 1 short day").exists)
        XCTAssertTrue(week("Week 12: 0 full days, 0 short days").exists)
        try app.auditAccessibility()
    }
}
