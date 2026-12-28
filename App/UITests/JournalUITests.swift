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
                    "label ENDSWITH 'of 5 min planned · 1 clean, 1 miss' OR value ENDSWITH 'of 5 min planned · 1 clean, 1 miss'"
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

    /// The calendar marks today's cell, and only today's, with its short
    /// practice, and clicking a day with practice opens it. Which day is
    /// today, gone or to come, and what its mark says, is JournalDayTests';
    /// the cells showing it is the calendar's glue. Along the way, the
    /// session's song step, its last, finished within a minute with no
    /// run, reads "not played", not "done", however few seconds it took
    /// (`SessionStep.timeTaken`).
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
        XCTAssertTrue(app.staticTexts["Song, Song A: not played"].exists, "no run, not played")
    }

    /// Steps skipped at once, in under 5 seconds, keep no paced time; the
    /// day's lines word them by the most time they took all the same
    /// (`SessionStep.timeTaken`, which `SessionStepTimeTests` pins, the
    /// words `KeptStepWordsTests`): Hear it first "skipped", the song's
    /// step "not played", never "done" or "no runs marked".
    @MainActor
    func testStepsSkippedAtOnceSayTheyWereSkipped() throws {
        // Arrange: ten minutes on Song A, every step but the last skipped
        // at once, then saved
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession("10 min", song: "Song A")
        app.finishSession()
        app.sheets.buttons["Done"].click()

        // Act: the journal, every day open
        app.outlines["Songs"].staticTexts["Journal"].click()
        XCTAssertTrue(app.buttons["Expand All"].appears(within: 10), "the journal open")
        app.buttons["Expand All"].click()

        // Assert
        let heard = app.staticTexts.matching(
            NSPredicate(
                format:
                    "(label BEGINSWITH %@ AND label ENDSWITH %@) OR (value BEGINSWITH %@ AND value ENDSWITH %@)",
                "Hear it first", ": skipped", "Hear it first", ": skipped")
        ).firstMatch
        XCTAssertTrue(heard.appears(within: 5), "Hear it first, skipped at once")
        XCTAssertTrue(
            app.staticTexts["Song, Song A: not played"].exists, "the song's step, skipped at once")
    }

    /// Previous Month clicked twice in a row goes back two months: the
    /// second click counts while the first's month is still read, and
    /// steps from the month asked for, not the one still shown.
    @MainActor
    func testPreviousMonthClickedTwiceGoesBackTwoMonths() throws {
        // Arrange: the journal open on this month
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Journal"].click()
        XCTAssertTrue(Self.text(Self.month(0), in: app).appears(within: 10))

        // Act
        app.buttons["Previous Month"].click()
        app.buttons["Previous Month"].click()

        // Assert
        XCTAssertTrue(
            Self.text(Self.month(-2), in: app).appears(within: 10), "both clicks count")
    }

    /// The title of the month `offset` months from this one.
    private static func month(_ offset: Int) -> String {
        let calendar = Calendar.current
        let first = calendar.dateInterval(of: .month, for: .now)?.start ?? .now
        let month = calendar.date(byAdding: .month, value: offset, to: first) ?? first
        return month.formatted(.dateTime.month(.wide).year())
    }

    /// A slow-down taken is kept as a share of the song's full speed,
    /// read back in BPM at its tempo: on a song whose tempo is known, the
    /// words the coach offered (`SessionModel.take`). With none known,
    /// it reads "Slow down." (`SessionHelpTests`).
    @MainActor
    func testWhyTheCoachOfferedHelpIsKeptWithWhatWasTried() throws {
        // Arrange: on a song whose tempo is known, three misses bring
        // help; one suggestion is tried
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.chooseSong("Song 120")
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

    /// A journal of an earlier version, set aside as the app opens
    /// (`Journal(storage:)`, whose rule `SettingAsideTests` pins), is said
    /// once (`JournalHost.notice`, the rule in `StartedFreshNoticesTests`):
    /// OK by its key, and not again at the next launch.
    @MainActor
    func testAJournalOfAnEarlierVersionIsSaidOnce() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.journal = .earlierVersion

        // Act: launch
        let app = library.launch()

        // Assert: said, for a change of shape
        let notice = Self.text("PracticeKit started a new practice history.", in: app)
        XCTAssertTrue(notice.appears(within: 10), "the launch says a new journal started")
        XCTAssertTrue(
            Self.text(
                "This version keeps your practice in a new way, so PracticeKit started a new "
                    + "practice history today. " + Self.startsAgain + "Your earlier history is "
                    + "kept, set aside on this Mac, and your earlier takes stay in your library's "
                    + "folder: click Show in Finder and open Songs, a song's folder, then takes and "
                    + "the folder in it. Select a take and press Space to listen. Click Add Again "
                    + "at the bottom of the window to list your songs. " + Self.addPeople,
                in: app
            )
            .exists, "it says why, all that starts again, and what to do")
        XCTAssertTrue(app.buttons["Show in Finder"].exists, "it offers Show in Finder")
        try app.auditAccessibility()

        // Act: OK, by its key
        app.typeKey(.return, modifierFlags: [])

        // Assert: gone, by OK rather than Show in Finder
        XCTAssertTrue(notice.disappears(within: 5), "OK closes it")
        XCTAssertTrue(app.outlines["Songs"].exists, "the window opens on the library")
        let finder = XCUIApplication(bundleIdentifier: "com.apple.finder")
        XCTAssertFalse(finder.wait(for: .runningForeground, timeout: 3), "Return is OK's")

        // Act: launch again
        app.relaunch()

        // Assert: not said again
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10), "the window opens again")
        XCTAssertFalse(notice.exists, "the notice is said once")
    }

    /// A library that keeps a journal of its own, as builds before kept
    /// it, is said at launch (`StartedFreshNotices`' rule), with no claim
    /// of a new start, and OK closes it.
    @MainActor
    func testALibraryKeepingItsOwnJournalIsSaid() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.journal = .keptInLibrary

        // Act: launch
        let app = library.launch()

        // Assert: said, for the library's journal
        let notice = Self.text("PracticeKit can't read this library's practice history.", in: app)
        XCTAssertTrue(notice.appears(within: 10), "the launch says the library's history is unread")
        XCTAssertTrue(
            Self.text(
                "This library holds a practice history from an earlier version, which this "
                    + "version can't read: the people who practiced with it, their streaks, "
                    + "goals, progress and recorded takes, its setlists, its songs' sections, "
                    + "chords, lyrics, key, tempo, tuning and capo, and each person's setup of "
                    + "each song. That history and its takes stay in this library's folder, but "
                    + "PracticeKit can't show them. To practice its songs, import their "
                    + "original song files: click Import Songs. Anyone who practiced with it "
                    + "can be added, if they aren't already: click the name at the top of the "
                    + "sidebar, then Add a Person.", in: app
            )
            .exists, "it says what the history held, where it stays, and what to do")

        // Act: OK
        app.buttons["OK"].click()

        // Assert: gone
        XCTAssertTrue(notice.disappears(within: 5), "OK closes it")
    }

    /// What the change of shape's notice says starts again.
    private static let startsAgain =
        "Everything starts again: the people who practice here, with their streaks, goals, "
        + "progress and takes; your setlists; each song's sections, chords, lyrics, key, tempo, "
        + "tuning and capo; and each person's setup of it: mix, speed and Key, chord shapes, "
        + "rigs and tab part. "

    /// How the change of shape's notice says people come back.
    private static let addPeople =
        "Anyone else who practices here can be added again: click the name at the top of the "
        + "sidebar, then Add a Person."

    /// The text `words` in `element`, by its label or its value, as macOS
    /// gives a text either.
    @MainActor
    private static func text(_ words: String, in element: XCUIElement) -> XCUIElement {
        element.staticTexts.matching(
            NSPredicate(format: "label == %@ OR value == %@", words, words)
        ).firstMatch
    }
}
