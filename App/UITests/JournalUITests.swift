import XCTest

final class JournalUITests: UITestCase {
    /// Practices one short session, rated About Right with a note, and
    /// opens the journal.
    @MainActor
    private func practiceThenOpenJournal() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.chooseSong("Song A")
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
        app.buttons["Clean"].click()
        app.typeKey(.return, modifierFlags: [])
        app.typeKey(.delete, modifierFlags: [])
        app.finishSession()
        app.sheets.radioButtons["About Right"].click()
        app.sheets.buttons["Add a Note…"].click()
        XCTAssertTrue(app.sheets.textFields.firstMatch.appears(within: 5))
        app.typeText("Chorus change still slow")
        app.sheets.buttons["Done"].click()
        app.outlines["Songs"].staticTexts["Journal"].click()
        XCTAssertTrue(app.staticTexts["Days"].appears(within: 10))
        return app
    }

    /// A practiced day opens to its session: its steps, note, block and
    /// how it felt, audited; at the top, the block's weeks, this one with
    /// its short day and its song, audited.
    @MainActor
    func testAPracticedDayOpensToItsSession() throws {
        // Arrange
        let app = practiceThenOpenJournal()

        // Act: open every day
        app.buttons["Expand All"].click()

        // Assert: the day's session, its note and how it felt, audited
        // The clean rep's tempo, when the song's is known, sits between.
        let step = app.staticTexts.matching(
            NSPredicate(
                format:
                    "(label BEGINSWITH %@ AND label ENDSWITH %@) OR (value BEGINSWITH %@ AND value ENDSWITH %@)",
                "Song, Song A: cold run clean; 1 clean", ", 1 miss",
                "Song, Song A: cold run clean; 1 clean", ", 1 miss"))
        XCTAssertTrue(step.firstMatch.appears(within: 5))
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
        try app.auditAccessibility()

        // Act: to the top of the journal, where the block is
        app.typeKey(.home, modifierFlags: [])

        // Assert: week 1 of 12 is this week, with one short day and six to
        // come, its song new; week 12 all to come
        let block = app.descendants(matching: .any)["Block"]
        XCTAssertTrue(block.appears(within: 5))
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

    @MainActor
    func testALaterSittingsFirstRunIsMarked() throws {
        // Arrange: two sittings on Song A, each run clean
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        for _ in 0..<2 {
            app.startSession()
            XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
            app.buttons["Clean"].click()
            app.stopSession()
            app.sheets.buttons["Done"].click()
        }
        app.outlines["Songs"].staticTexts["Journal"].click()
        XCTAssertTrue(app.staticTexts["Days"].appears(within: 10))

        // Act
        app.buttons["Expand All"].click()

        // Assert: the first sitting's cold run, then the second's first run
        for run in ["cold run clean", "first run clean; 1 clean"] {
            let line = "Song, Song A: \(run)"
            let step = app.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", line, line))
            XCTAssertTrue(step.firstMatch.appears(within: 5), run)
        }
    }

    /// Also checks that a song plays but records no take, as a take is
    /// kept for the person who recorded it and nobody can be read: the
    /// player's own refusal (`PlayerModel.toggleRecording()`), naming the
    /// journal and saying the takes are safe, in place of its takes area's
    /// line that says they're kept.
    @MainActor
    func testAJournalThatCantOpenSaysNothingIsBeingSaved() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.journalWontOpen = true

        // Act
        let app = library.launch()

        // Assert: said in the window, with the way to another folder
        let problem = app.groups["Library problem"]
        XCTAssertTrue(problem.appears(within: 10))
        let said = problem.staticTexts.matching(
            NSPredicate(
                format: "label BEGINSWITH %@ OR value BEGINSWITH %@",
                "Your practice journal couldn't be opened",
                "Your practice journal couldn't be opened")
        ).firstMatch
        XCTAssertTrue(said.exists)
        XCTAssertFalse(problem.buttons["Dismiss"].exists, "nothing is saved until it opens")
        try app.auditAccessibility()

        // Act: a song, with nobody practicing
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Record"].appears(within: 10), "the song opens")

        // Assert: the takes kept
        let kept = app.staticTexts.matching(
            NSPredicate(
                format: "label BEGINSWITH %@ OR value BEGINSWITH %@",
                "Any takes recorded along with this song are kept",
                "Any takes recorded along with this song are kept")
        ).firstMatch
        XCTAssertTrue(kept.appears(within: 5), "the takes area says the takes are kept")

        // Act: Record
        app.typeKey("r", modifierFlags: [])

        // Assert: no take, and why, pointing at the notice, the takes safe, said once
        let why = "Can't record while your practice journal isn't open"
        let safe = "Your takes are safe, and show here again then."
        let refusal = app.staticTexts.matching(
            NSPredicate(
                format: "(label BEGINSWITH %@ OR value BEGINSWITH %@) "
                    + "AND (label ENDSWITH %@ OR value ENDSWITH %@)", why, why, safe, safe)
        ).firstMatch
        XCTAssertTrue(refusal.appears(within: 5), why)
        XCTAssertFalse(app.buttons["Stop Recording"].exists, "nothing is recorded")
        XCTAssertFalse(kept.exists, "the takes said to be kept once, in the refusal")

        // Act: the way to another folder
        problem.buttons["Choose Library Folder…"].click()

        // Assert: Settings, on the library's pane
        XCTAssertTrue(app.windows["Library"].appears(within: 10))
    }

    /// The calendar marks today's cell, and only today's, with its short
    /// practice, and clicking a day with practice opens it. Which day is
    /// today, gone or to come, and what its mark says, is JournalDayTests';
    /// the cells showing it is the calendar's glue.
    @MainActor
    func testClickingADayWithPracticeOpensIt() throws {
        // Arrange: one finished session today
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.chooseSong("Song A")
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        app.finishSession()
        app.sheets.buttons["Done"].click()

        // Act: open the journal
        app.outlines["Songs"].staticTexts["Journal"].click()

        // Assert: today's cell says so, with its short practice, and no
        // other cell is today
        let today = Date.now.formatted(.dateTime.month(.wide).day())
        let cell = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Today, \(today): short practice")
        ).firstMatch
        XCTAssertTrue(cell.appears(within: 10))
        XCTAssertEqual(
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Today, ")).count, 1)

        // Act: click today, its day collapsed
        if app.buttons["Collapse All"].exists { app.buttons["Collapse All"].click() }
        cell.click()

        // Assert: the day opens, and clicking did not mark a lesson
        let opened = app.disclosureTriangles.matching(NSPredicate(format: "value == 1")).firstMatch
        XCTAssertTrue(opened.appears(within: 5))
        XCTAssertFalse(cell.label.hasSuffix("lesson day"))
    }

    @MainActor
    func testWhyTheCoachOfferedHelpIsKeptWithWhatWasTried() throws {
        // Arrange: three misses bring help; one suggestion is tried
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.chooseSong("Song A")
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Miss"].appears(within: 10))
        app.buttons["Miss"].click()  // the cold run
        for _ in 0..<3 { app.typeKey(.delete, modifierFlags: []) }
        XCTAssertTrue(app.staticTexts["Three misses in a row"].appears(within: 5))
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
        XCTAssertTrue(app.staticTexts["Days"].appears(within: 10))
        app.buttons["Expand All"].click()

        // Assert
        let line = "Help: Three misses in a row. Tried: \(suggestion)"
        XCTAssertTrue(
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "label == %@ OR value == %@", line, line))
                .firstMatch.appears(within: 5), line)
    }
}
