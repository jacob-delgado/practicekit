import XCTest

final class ReportsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testSharingAReportAsksWhichDaysAndPassesTheAudit() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))

        // Act
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()

        // Assert
        XCTAssertTrue(app.sheets.staticTexts["Share Practice Report"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.sheets.radioButtons["This Week"].exists)
        try app.auditAccessibility()
        app.sheets.buttons["Cancel"].click()
        XCTAssertTrue(app.menuBars.menuBarItems["File"].exists)
    }

    /// Days with no practice make no report, and the sheet says so, where
    /// it used to save an empty one.
    @MainActor
    func testDaysWithNoPracticeMakeNoReport() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))

        // Act
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()

        // Assert
        let note = "No practice or recordings in these days yet, so there's nothing to share."
        XCTAssertTrue(
            app.sheets.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", note, note)
            ).firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.sheets.buttons["Save Report…"].isEnabled)
        XCTAssertFalse(app.sheets.buttons["Share…"].isEnabled)
        app.sheets.buttons["Cancel"].click()
    }

    @MainActor
    func testARecordedTakeCanGoAlongWithTheReport() throws {
        // Arrange: a take of Song A, recorded today
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Record"].waitForExistence(timeout: 10))
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(app.buttons["Stop Recording"].waitForExistence(timeout: 5))
        sleep(2)
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(
            app.checkBoxes.matching(NSPredicate(format: "label BEGINSWITH 'Take 1, from '"))
                .firstMatch.waitForExistence(timeout: 5))

        // Act
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()

        // Assert: the take is offered, on, as the person's own choice
        let include = app.sheets.checkBoxes["Include my recordings (1 take)"]
        XCTAssertTrue(include.waitForExistence(timeout: 5))
        XCTAssertEqual(include.value as? Int, 1)
        app.sheets.buttons["Cancel"].click()
    }

    /// A day's notes show what they say, so the person knows which to keep
    /// private without remembering each by date.
    @MainActor
    func testANoteToShareShowsWhatItSays() throws {
        // Arrange: a session today with a note
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.chooseSong("Song A")
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        app.finishSession()
        app.sheets.buttons["Add a Note…"].click()
        XCTAssertTrue(app.sheets.textFields.firstMatch.waitForExistence(timeout: 5))
        app.typeText("Chorus change still slow")
        app.sheets.buttons["Done"].click()

        // Act
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()

        // Assert
        XCTAssertTrue(
            app.sheets.checkBoxes.matching(
                NSPredicate(format: "label CONTAINS 'Chorus change still slow'")
            ).firstMatch.waitForExistence(timeout: 5))
        app.sheets.buttons["Cancel"].click()
    }

    @MainActor
    func testAReportCanCoverDaysThePersonChooses() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()
        XCTAssertTrue(app.sheets.radioButtons["Days I Choose"].waitForExistence(timeout: 5))

        // Act
        app.sheets.radioButtons["Days I Choose"].click()

        // Assert: the first and last day to choose
        XCTAssertTrue(app.sheets.datePickers["From"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.sheets.datePickers["To"].exists)
        try app.auditAccessibility()
        app.sheets.buttons["Cancel"].click()
    }

    @MainActor
    func testAReviewOpensWithNoFieldTakingTheKeyboard() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Review This Week’s Report"].click()
        let review = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Review'"))
            .firstMatch
        XCTAssertTrue(review.waitForExistence(timeout: 10))
        let suggest = review.buttons["Suggest a Goal…"]
        XCTAssertTrue(suggest.waitForExistence(timeout: 5))
        let typedIn = app.textFields.matching(NSPredicate(format: "value CONTAINS 'q'"))

        // Act: keys pressed as the window opens
        app.typeKey("q", modifierFlags: [])
        app.typeKey(.upArrow, modifierFlags: [])

        // Assert: they went into no field, and no date waits for them
        XCTAssertEqual(typedIn.count, 0)
        XCTAssertEqual(review.datePickers.count, 0)

        // Act: the goal's fields asked for, the goal chosen, then the key
        suggest.click()
        let goal = app.popovers.textFields["Goal"]
        XCTAssertTrue(goal.waitForExistence(timeout: 5))
        goal.click()
        app.typeKey("q", modifierFlags: [])

        // Assert: now it goes in
        XCTAssertEqual(typedIn.count, 1)
    }

    /// A report of days with no session still takes a comment: on all
    /// its days, from a button, as a field on the page would take the
    /// keyboard.
    @MainActor
    func testACommentOnAllTheDaysOpensFromAButton() throws {
        // Arrange: this week's report, of no session, opened for review
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Review This Week’s Report"].click()
        let review = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Review'"))
            .firstMatch
        let open = review.buttons["Comment on All These Days…"]
        XCTAssertTrue(open.waitForExistence(timeout: 10))

        // Act
        open.click()

        // Assert: the field, ready to type in
        let field = review.textFields["Comment on all these days"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        app.typeKey("q", modifierFlags: [])
        XCTAssertEqual(field.value as? String, "q")
    }

    @MainActor
    func testAReplyIsSignedAsWhoeverIsPracticingWithNoNameToType() throws {
        // Arrange: who's practicing, as the person menu says
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        let menu = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Who's practicing: ")
        ).firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        let name = menu.label.replacingOccurrences(of: "Who's practicing: ", with: "")

        // Act
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Review This Week’s Report"].click()

        // Assert: signed as them, nothing asks for a name, and it can go
        let review = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Review'"))
            .firstMatch
        XCTAssertTrue(review.waitForExistence(timeout: 10))
        let send = review.buttons["Send Reply…"]
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        let signed = review.staticTexts.matching(
            NSPredicate(
                format: "label BEGINSWITH %@ OR value BEGINSWITH %@", "Signed as \(name).",
                "Signed as \(name)."))
        XCTAssertTrue(signed.firstMatch.waitForExistence(timeout: 5), "signed as \(name)")
        XCTAssertFalse(review.textFields["Your name"].exists)
        XCTAssertTrue(send.isEnabled)
    }

    @MainActor
    func testAReviewerSeesTheSessionsAndHearsTheTakes() throws {
        // Arrange: a session finished and a take of Song A recorded today
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.chooseSong("Song A")
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        app.finishSession()
        app.sheets.buttons["Done"].click()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Record"].waitForExistence(timeout: 10))
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(app.buttons["Stop Recording"].waitForExistence(timeout: 5))
        sleep(2)
        app.typeKey("r", modifierFlags: [])

        // Act: this week's report, opened for review
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Review This Week’s Report"].click()

        // Assert: the session, with the take to play under it
        let review = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Review'"))
            .firstMatch
        XCTAssertTrue(review.waitForExistence(timeout: 10))
        XCTAssertTrue(review.buttons["Play Song A take"].waitForExistence(timeout: 5))
        XCTAssertTrue(
            review.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH 'Take, ' OR value BEGINSWITH 'Take, '")
            ).firstMatch.exists)
        XCTAssertFalse(review.staticTexts["Recordings"].exists)
        review.buttons["Play Song A take"].click()
        XCTAssertTrue(review.buttons["Stop Song A take"].waitForExistence(timeout: 5))
        try app.auditAccessibility()

        // Act: a comment on the moment playing
        review.buttons["Comment on This Moment"].click()

        // Assert: it starts today's comment, at the take's time
        let today = Date.now.formatted(.dateTime.weekday(.wide).month().day())
        let field = review.textFields["Comment on \(today)"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertTrue(
            (field.value as? String)?.hasPrefix("At 0:0") == true,
            "\(field.value ?? "nil")")
        XCTAssertTrue((field.value as? String)?.contains("in the Song A take: ") == true)
    }

    /// A day of one session asks for one comment: a field for the session
    /// and another for the day asked the same thing twice.
    @MainActor
    func testADayOfOneSessionHasOneCommentField() throws {
        // Arrange: one session today
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession("5 min", song: "Song A")
        app.finishSession()
        app.sheets.buttons["Done"].click()

        // Act: this week's report, opened for review
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Review This Week’s Report"].click()

        // Assert
        let review = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Review'"))
            .firstMatch
        XCTAssertTrue(review.waitForExistence(timeout: 10))
        let today = Date.now.formatted(.dateTime.weekday(.wide).month().day())
        XCTAssertTrue(review.textFields["Comment on \(today)"].waitForExistence(timeout: 5))
        XCTAssertEqual(
            review.textFields.matching(NSPredicate(format: "label BEGINSWITH 'Comment on'")).count,
            1)
    }

    @MainActor
    func testAReviewerSeesEachRepsTempoAndTheSongsFullSpeed() throws {
        // Arrange: a session on Song 120 at full speed, the cold run and two
        // clean, which felt about right
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession("5 min", song: "Song 120")
        XCTAssertTrue(app.buttons["Clean"].waitForExistence(timeout: 10))
        app.buttons["Clean"].click()
        for _ in 0..<2 { app.typeKey(.return, modifierFlags: []) }
        app.finishSession()
        app.sheets.radioButtons["About Right"].click()
        app.sheets.buttons["Done"].click()

        // Act: this week's report, opened for review
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Review This Week’s Report"].click()

        // Assert: the session's song at full speed and how it felt, then
        // the step's cold run and each rep's tempo
        let review = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Review'"))
            .firstMatch
        XCTAssertTrue(review.waitForExistence(timeout: 10))
        let heading = "Song 120 (full speed 120 BPM), felt about right"
        XCTAssertTrue(
            review.staticTexts.matching(
                NSPredicate(format: "label ENDSWITH %@ OR value ENDSWITH %@", heading, heading)
            ).firstMatch.waitForExistence(timeout: 5))
        let line = "Song, Song 120: Cold run clean at 120 BPM · clean at 120, 120 BPM"
        XCTAssertTrue(
            review.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", line, line)
            ).firstMatch.exists)
        // and at the top, the song's best clean tempo that day
        XCTAssertTrue(review.staticTexts["Song 120: 120 BPM (full speed 120 BPM)"].exists)
    }

    @MainActor
    func testAReportCanBeSharedThroughTheShareMenu() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()
        XCTAssertTrue(app.sheets.buttons["Share…"].waitForExistence(timeout: 5))

        // Act
        app.sheets.buttons["Share…"].click()

        // Assert: the system's share menu opens on the report
        let menu = app.menus.firstMatch
        XCTAssertTrue(
            menu.waitForExistence(timeout: 10),
            app.descendants(matching: .any).allElementsBoundByIndex.prefix(40)
                .map { "\($0.elementType.rawValue):\($0.label)" }.joined(separator: "; "))
        // Escape closes the menu, and on some Macs the sheet behind it too
        app.typeKey(.escape, modifierFlags: [])
        if app.sheets.buttons["Cancel"].waitForExistence(timeout: 2) {
            app.sheets.buttons["Cancel"].click()
        }
    }
}
