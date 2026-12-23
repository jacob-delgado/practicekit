import XCTest

/// A report opened for review: what the reviewer reads, the comments and
/// goals they write, and the reply they sign.
final class ReportReviewUITests: UITestCase {
    @MainActor
    func testAReviewOpensWithNoFieldTakingTheKeyboard() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        let review = reviewThisWeek(in: app)
        XCTAssertTrue(review.appears(within: 10))
        let suggest = review.buttons["Suggest a Goal…"]
        XCTAssertTrue(suggest.appears(within: 5))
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
        XCTAssertTrue(goal.appears(within: 5))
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
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        let review = reviewThisWeek(in: app)
        let open = review.buttons["Comment on All These Days…"]
        XCTAssertTrue(open.appears(within: 10))

        // Act
        open.click()

        // Assert: the field, ready to type in
        let field = review.textFields["Comment on all these days"]
        XCTAssertTrue(field.appears(within: 5))
        app.typeKey("q", modifierFlags: [])
        XCTAssertEqual(field.value as? String, "q")
    }

    /// A reply sent before that this Mac can't read is said above Send
    /// Reply…, as a caution comes before what it's about, with Try Again
    /// and the library's drive to check, as it may be unplugged; so is
    /// the reply that may have been written since, sharing both.
    @MainActor
    func testAReplySentBeforeThatCantBeReadIsSaidAboveSendReply() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"], repliesUnreadable: true).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))

        // Act
        let review = reviewThisWeek(in: app)

        // Assert: said above Send Reply…, with Try Again
        let send = review.buttons["Send Reply…"]
        XCTAssertTrue(send.appears(within: 10))
        let copy = "This Mac couldn't read its copy of the reply you sent"
        let said = review.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", copy, copy)
        ).firstMatch
        XCTAssertTrue(said.appears(within: 5))
        XCTAssertLessThan(said.frame.maxY, send.frame.minY, "the warning is above Send Reply…")
        let writing = "This Mac couldn't read its copy of the reply you may have been writing"
        let written = review.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", writing, writing)
        ).firstMatch
        XCTAssertTrue(written.exists, "the reply as written said too")
        XCTAssertLessThan(written.frame.maxY, send.frame.minY, "also above Send Reply…")
        let tryAgain = review.buttons.matching(NSPredicate(format: "label == 'Try Again'"))
        XCTAssertEqual(tryAgain.count, 1, "one Try Again")
        let drive =
            "Check that your library's folder opens in Finder (Settings › Library › Show in "
            + "Finder). If it's on an external drive, check that the drive is connected. Then "
            + "click Try Again."
        let checkTheDrive = review.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", drive, drive))
        XCTAssertEqual(checkTheDrive.count, 1, "the drive to check, said once")
    }

    /// A report another version of PracticeKit wrote opens to a page that
    /// says so and what to do next, with nothing to press: an older one's
    /// asks its person to update and share it again; a newer one's, in a
    /// build that can't update itself, as a UI test's, says to install the
    /// newest PracticeKit, with no Check for Updates (its preview shows
    /// the button, pressed by Return). ⌘W closes each, and the audit runs
    /// on both. The sentences are `ReportFileTests`'; this is the only
    /// check of `ReviewView`'s glue into them: whether it says the app
    /// can check for updates.
    @MainActor
    func testAReportAnotherVersionWroteSaysWhatToDoNext() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.reviewedAs = [.older, .newer]
        let app = library.launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        let older =
            "This report is from an older version of PracticeKit, which this one can't read. Ask "
        let newer =
            "This report is from a newer version of PracticeKit. Install the newest PracticeKit "
            + "to open it."

        // Act: review this week's report, as an older PracticeKit wrote it
        let review = reviewThisWeek(in: app)

        // Assert: it asks its person to update and share it again
        XCTAssertTrue(review.appears(within: 10), "the review window opens")
        XCTAssertTrue(
            review.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", older, older)
            ).firstMatch.appears(within: 5),
            "the page says an older PracticeKit wrote it, and to ask its person to update")
        XCTAssertFalse(review.buttons["Check for Updates…"].exists, "nothing to update here")
        try app.auditAccessibility()

        // Act: close it by its key
        app.typeKey("w", modifierFlags: .command)

        // Assert: closed
        XCTAssertTrue(review.disappears(within: 5), "⌘W closes the review window")

        // Act: review it again, as a newer PracticeKit wrote it
        let reopened = reviewThisWeek(in: app)

        // Assert: it says to install the newest PracticeKit, with no button
        XCTAssertTrue(reopened.appears(within: 10), "the review window opens again")
        XCTAssertTrue(
            reopened.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", newer, newer)
            ).firstMatch.appears(within: 5),
            "the page says a newer PracticeKit wrote it, and to install the newest")
        XCTAssertFalse(
            reopened.buttons["Check for Updates…"].exists,
            "a build that can't update itself offers no Check for Updates")
        try app.auditAccessibility()

        // Act: close it by its key
        app.typeKey("w", modifierFlags: .command)

        // Assert: closed
        XCTAssertTrue(reopened.disappears(within: 5), "⌘W closes it again")
    }

    /// A suggested goal has Today's kinds, so the person's Today can
    /// track it once accepted.
    @MainActor
    func testAReviewerSuggestsMinutesOfPractice() throws {
        // Arrange: this week's report, opened for review, a goal asked for
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        let review = reviewThisWeek(in: app)
        let suggest = review.buttons["Suggest a Goal…"]
        XCTAssertTrue(suggest.appears(within: 10))
        suggest.click()
        XCTAssertTrue(app.popovers.radioButtons["Minutes"].appears(within: 5))

        // Act: a tempo goal of 90 typed, then Minutes chosen
        app.popovers.radioButtons["Tempo"].click()
        let tempo = app.popovers.textFields["5 clean in a row at … BPM"]
        XCTAssertTrue(tempo.appears(within: 5))
        tempo.click()
        app.typeText("90")
        app.popovers.radioButtons["Minutes"].click()

        // Assert: a number typed for one kind isn't one for another, so
        // nothing to add until minutes are typed
        let minutes = app.popovers.textFields["minutes of practice"]
        XCTAssertTrue(minutes.appears(within: 5))
        XCTAssertFalse(app.popovers.buttons["Add"].isEnabled)

        // Act: twenty minutes of practice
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
            ).firstMatch.appears(within: 5))
    }

    /// A goal suggested by mistake is taken back by its button, or by
    /// the Delete key once it is clicked.
    @MainActor
    func testASuggestedGoalIsRemovedByItsButtonOrTheDeleteKey() throws {
        // Arrange: two goals in words suggested
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        let review = reviewThisWeek(in: app)
        let suggest = review.buttons["Suggest a Goal…"]
        XCTAssertTrue(suggest.appears(within: 10))
        for words in ["Verse by heart", "Chorus with the click"] {
            suggest.click()
            XCTAssertTrue(app.popovers.textFields["Goal"].appears(within: 5))
            app.typeText(words)
            app.typeKey(.return, modifierFlags: [])
        }
        let goal = { (words: String) in
            review.staticTexts.matching(
                NSPredicate(
                    format: "label ENDSWITH %@ OR value ENDSWITH %@", ": \(words)", ": \(words)")
            ).firstMatch
        }
        XCTAssertTrue(goal("Chorus with the click").appears(within: 5))

        // Act: one by its button
        review.buttons["Remove Verse by heart"].click()

        // Assert
        XCTAssertTrue(goal("Verse by heart").disappears(within: 5))

        // Act: the other clicked, then Delete
        goal("Chorus with the click").click()
        app.typeKey(.delete, modifierFlags: [])

        // Assert
        XCTAssertTrue(goal("Chorus with the click").disappears(within: 5))
    }

    @MainActor
    func testAReplyIsSignedAsWhoeverIsPracticingWithNoNameToType() throws {
        // Arrange: who's practicing, as the person menu says
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        let menu = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Who's practicing: ")
        ).firstMatch
        XCTAssertTrue(menu.appears(within: 10))
        let name = menu.label.replacingOccurrences(of: "Who's practicing: ", with: "")

        // Act
        let review = reviewThisWeek(in: app)

        // Assert: signed as them, nothing asks for a name, and it can go
        XCTAssertTrue(review.appears(within: 10))
        let send = review.buttons["Send Reply…"]
        XCTAssertTrue(send.appears(within: 5))
        let signed = review.staticTexts.matching(
            NSPredicate(
                format: "label BEGINSWITH %@ OR value BEGINSWITH %@", "Signed as \(name).",
                "Signed as \(name)."))
        XCTAssertTrue(signed.firstMatch.appears(within: 5), "signed as \(name)")
        XCTAssertFalse(review.textFields["Your name"].exists)
        XCTAssertTrue(send.isEnabled)
    }

    /// A session on Song 120 at full speed, the cold run and five clean,
    /// with a take of it recorded before it ends, which felt about right.
    /// A take is heard under the session it was recorded in.
    /// Asks for this week's report to be reviewed, from the File menu,
    /// and returns the review window.
    @MainActor
    private func reviewThisWeek(in app: XCUIApplication) -> XCUIElement {
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Review This Week’s Report"].click()
        return app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Review'")).firstMatch
    }

    @MainActor
    private func practiceSong120RecordingATake() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession("5 min", song: "Song 120")
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
        app.buttons["Clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(app.buttons["Stop Recording"].appears(within: 5))
        // Recording a moment, so the take holds sound to keep.
        sleep(2)
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(app.buttons["Record"].appears(within: 5))
        app.finishSession()
        app.sheets.radioButtons["About Right"].click()
        app.sheets.buttons["Done"].click()
        return app
    }

    /// What the reviewer reads of a session, and the take they hear under
    /// it. A day of one session asks for one comment: a field for the
    /// session and another for the day asked the same thing twice.
    @MainActor
    func testAReviewerSeesTheSessionsAndHearsTheTakes() throws {
        // Arrange
        let app = practiceSong120RecordingATake()

        // Act: this week's report, opened for review
        let review = reviewThisWeek(in: app)

        // Assert: the session's song at full speed and how it felt, then
        // the step's cold run, each rep's tempo and what they held. What a
        // heading and a step's line say is ReportSessionHeadingTests' and
        // ReportStepLineTests'; that the review shows them is this test's.
        XCTAssertTrue(review.appears(within: 10))
        let heading = "Song 120 (full speed 120 BPM), felt about right"
        XCTAssertTrue(
            review.staticTexts.matching(
                NSPredicate(format: "label ENDSWITH %@ OR value ENDSWITH %@", heading, heading)
            ).firstMatch.appears(within: 5))
        let line =
            "Song, Song 120: Cold run clean at 120 BPM · clean at 120 ×5 BPM · held 5 in a row at 120"
        XCTAssertTrue(
            review.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", line, line)
            ).firstMatch.exists)
        // and at the top, the tempo the song held that day
        let day = Date.now.formatted(.dateTime.month(.abbreviated).day())
        let held = "Song 120 (full speed 120 BPM): 120 BPM on \(day) (full speed)"
        XCTAssertTrue(
            review.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", held, held)
            ).firstMatch.exists)

        // Assert: one comment field for the day, its session's own left out
        let today = Date.now.formatted(.dateTime.weekday(.wide).month().day())
        let field = review.textFields["Comment on \(today)"]
        XCTAssertTrue(field.appears(within: 5))
        XCTAssertEqual(
            review.textFields.matching(NSPredicate(format: "label BEGINSWITH 'Comment on'")).count,
            1)

        // Assert: the take to play under the session, none left over
        XCTAssertTrue(review.buttons["Play Song 120 take"].appears(within: 5))
        XCTAssertTrue(
            review.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH 'Take, ' OR value BEGINSWITH 'Take, '")
            ).firstMatch.exists)
        XCTAssertFalse(review.staticTexts["Recordings"].exists)

        // Act: play the take
        review.buttons["Play Song 120 take"].click()

        // Assert: playing, audited
        XCTAssertTrue(review.buttons["Stop Song 120 take"].appears(within: 5))
        try app.auditAccessibility()

        // Act: a comment on the moment playing
        review.buttons["Comment on This Moment"].click()

        // Assert: it starts today's comment, at the take's time
        let commented = field.satisfies(within: 5) {
            let said = $0.value as? String ?? ""
            return said.hasPrefix("At 0:0") && said.contains("in the Song 120 take: ")
        }
        XCTAssertTrue(commented, "\(field.value ?? "nil")")
    }
}
