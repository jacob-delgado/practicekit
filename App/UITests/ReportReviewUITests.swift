import XCTest

/// A report opened for review: what the reviewer reads, the comments and
/// goals they write, and the reply they sign.
final class ReportReviewUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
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

        // Act: the goal's fields asked for, then the key, nothing clicked
        suggest.click()
        let goal = app.popovers.textFields["Goal"]
        XCTAssertTrue(goal.waitForExistence(timeout: 5))
        app.typeKey("q", modifierFlags: [])

        // Assert: it goes into the goal, not the date
        XCTAssertEqual(goal.value as? String, "q")
        XCTAssertTrue(app.popovers.datePickers["Due by"].exists)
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

    /// A suggested goal has Today's kinds, so the person's Today can
    /// track it once accepted.
    @MainActor
    func testAReviewerSuggestsMinutesOfPractice() throws {
        // Arrange: this week's report, opened for review, a goal asked for
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Review This Week’s Report"].click()
        let review = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Review'"))
            .firstMatch
        let suggest = review.buttons["Suggest a Goal…"]
        XCTAssertTrue(suggest.waitForExistence(timeout: 10))
        suggest.click()
        XCTAssertTrue(app.popovers.radioButtons["Minutes"].waitForExistence(timeout: 5))

        // Act: twenty minutes of practice
        app.popovers.radioButtons["Minutes"].click()
        let minutes = app.popovers.textFields["minutes of practice"]
        XCTAssertTrue(minutes.waitForExistence(timeout: 5))
        minutes.doubleClick()
        app.typeText("20")
        app.popovers.buttons["Add"].click()

        // Assert: listed as Today says it, by its day
        XCTAssertTrue(
            review.staticTexts.matching(
                NSPredicate(
                    format:
                        "(label BEGINSWITH 'By ' OR value BEGINSWITH 'By ') AND (label ENDSWITH %@ OR value ENDSWITH %@)",
                    ": 20 minutes of practice", ": 20 minutes of practice")
            ).firstMatch.waitForExistence(timeout: 5))
    }

    /// A goal suggested by mistake is taken back by its button, or by
    /// the Delete key once it is clicked.
    @MainActor
    func testASuggestedGoalIsRemovedByItsButtonOrTheDeleteKey() throws {
        // Arrange: two goals in words suggested
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Review This Week’s Report"].click()
        let review = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Review'"))
            .firstMatch
        let suggest = review.buttons["Suggest a Goal…"]
        XCTAssertTrue(suggest.waitForExistence(timeout: 10))
        for words in ["Verse by heart", "Chorus with the click"] {
            suggest.click()
            XCTAssertTrue(app.popovers.textFields["Goal"].waitForExistence(timeout: 5))
            app.typeText(words)
            app.typeKey(.return, modifierFlags: [])
        }
        let goal = { (words: String) in
            review.staticTexts.matching(
                NSPredicate(
                    format: "label ENDSWITH %@ OR value ENDSWITH %@", ": \(words)", ": \(words)")
            ).firstMatch
        }
        XCTAssertTrue(goal("Chorus with the click").waitForExistence(timeout: 5))

        // Act: one by its button
        review.buttons["Remove Verse by heart"].click()

        // Assert
        XCTAssertTrue(goal("Verse by heart").waitForNonExistence(timeout: 5))

        // Act: the other clicked, then Delete
        goal("Chorus with the click").click()
        app.typeKey(.delete, modifierFlags: [])

        // Assert
        XCTAssertTrue(goal("Chorus with the click").waitForNonExistence(timeout: 5))
    }

    /// A number typed for one kind isn't one for another.
    @MainActor
    func testANumberTypedForOneKindIsClearedForAnother() throws {
        // Arrange: a tempo goal of 90 typed
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].waitForExistence(timeout: 10))
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Review This Week’s Report"].click()
        let review = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Review'"))
            .firstMatch
        let suggest = review.buttons["Suggest a Goal…"]
        XCTAssertTrue(suggest.waitForExistence(timeout: 10))
        suggest.click()
        XCTAssertTrue(app.popovers.radioButtons["Minutes"].waitForExistence(timeout: 5))
        app.popovers.radioButtons["Tempo"].click()
        let tempo = app.popovers.textFields["5 clean in a row at … BPM"]
        XCTAssertTrue(tempo.waitForExistence(timeout: 5))
        tempo.click()
        app.typeText("90")

        // Act
        app.popovers.radioButtons["Minutes"].click()

        // Assert: nothing to add until minutes are typed
        let minutes = app.popovers.textFields["minutes of practice"]
        XCTAssertTrue(minutes.waitForExistence(timeout: 5))
        XCTAssertFalse(app.popovers.buttons["Add"].isEnabled)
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
        // Long enough to play on through the audit: a take that plays to
        // its end offers Play again, and no moment to comment on.
        sleep(10)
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
        // Arrange: a session on Song 120 at full speed, the cold run and
        // five clean, which felt about right
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession("5 min", song: "Song 120")
        XCTAssertTrue(app.buttons["Clean"].waitForExistence(timeout: 10))
        app.buttons["Clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        app.finishSession()
        app.sheets.radioButtons["About Right"].click()
        app.sheets.buttons["Done"].click()

        // Act: this week's report, opened for review
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Review This Week’s Report"].click()

        // Assert: the session's song at full speed and how it felt, then
        // the step's cold run, each rep's tempo and what they held
        let review = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Review'"))
            .firstMatch
        XCTAssertTrue(review.waitForExistence(timeout: 10))
        let heading = "Song 120 (full speed 120 BPM), felt about right"
        XCTAssertTrue(
            review.staticTexts.matching(
                NSPredicate(format: "label ENDSWITH %@ OR value ENDSWITH %@", heading, heading)
            ).firstMatch.waitForExistence(timeout: 5))
        let line =
            "Song, Song 120: Cold run clean at 120 BPM · clean at 120 ×5 BPM · held 5 in a row at 120"
        XCTAssertTrue(
            review.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", line, line)
            ).firstMatch.exists)
        // and at the top, the tempo the song held that day
        let today = Date.now.formatted(.dateTime.month(.abbreviated).day())
        let held = "Song 120 (full speed 120 BPM): 120 BPM on \(today) (full speed)"
        XCTAssertTrue(
            review.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", held, held)
            ).firstMatch.exists)
    }
}
