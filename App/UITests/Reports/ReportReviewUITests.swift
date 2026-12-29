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
        let field = review.textViews["Comment on all these days"]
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
    /// says so and what to do next, with nothing to press: an earlier
    /// one's asks its person to update and share a new report; a newer
    /// one's, in a build that can't update itself, as a UI test's, says to
    /// install the newest PracticeKit, with no Check for Updates (its
    /// preview shows the button, pressed by Return). ⌘W closes each, and
    /// the audit runs on both. The sentences are `ReportFileTests`'; this
    /// is the only check of `ReviewView`'s glue into them: whether it says
    /// the app can check for updates.
    @MainActor
    func testAReportAnotherVersionWroteSaysWhatToDoNext() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.reviewedAs = [.older, .newer]
        let app = library.launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        let older =
            "This report was made by an earlier PracticeKit, which this one can't read, and "
        let newer =
            "This report is from a newer version of PracticeKit. Install the newest PracticeKit "
            + "to open it."

        // Act: review this week's report, as an older PracticeKit wrote it
        let review = reviewThisWeek(in: app)

        // Assert: it asks its person to update and share a new report
        XCTAssertTrue(review.appears(within: 10), "the review window opens")
        XCTAssertTrue(
            review.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", older, older)
            ).firstMatch.appears(within: 5),
            "the page says an earlier PracticeKit made it, which this one can't read")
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
    /// track it once accepted; its popover, open, passes the audit, named
    /// for VoiceOver.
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
        try app.auditAccessibility()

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

        // Assert: theirs, nothing asks for a name, and it can go
        XCTAssertTrue(review.appears(within: 10))
        let send = review.buttons["Send Reply…"]
        XCTAssertTrue(send.appears(within: 5))
        let theirs = "This is \(name)'s reply."
        let said = review.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", theirs, theirs))
        XCTAssertTrue(said.firstMatch.appears(within: 5), "said to be \(name)'s")
        XCTAssertFalse(review.textFields["Your name"].exists)
        XCTAssertTrue(send.isEnabled)
    }

    /// A report opened again from another file of it, a copy sent twice,
    /// brings its window forward with what is written there, never a
    /// second window keeping the same reply over the first's.
    @MainActor
    func testTheSameReportFromAnotherFileOpensInItsWindow() throws {
        // Arrange: this week's report open for review, a comment written
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Review This Week’s Report"].click()
        let reviews = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Review'"))
        let open = reviews.firstMatch.buttons["Comment on All These Days…"]
        XCTAssertTrue(open.appears(within: 10))
        open.click()
        let field = reviews.firstMatch.textViews["Comment on all these days"]
        XCTAssertTrue(field.appears(within: 5))
        app.typeText("Lovely tone")

        // The File menu's report commands are the main window's.
        bringForward(in: app) { self.personMenu(in: app).isHittable }

        // Act: the report opened from a copy of its file
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Review This Week’s Report From a Copy"].click()

        // Assert: its window brought forward, the only one, still holding
        // what was written
        XCTAssertTrue(
            app.windows.element(boundBy: 0).satisfies(within: 5) { $0.title.hasPrefix("Review") },
            "a review in front")
        XCTAssertTrue(
            reviews.element(boundBy: 1).staysAway(for: 3), "no second window on the report")
        XCTAssertEqual(reviews.count, 1, "one review window on the report")
        XCTAssertTrue(
            field.satisfies(within: 5) { ($0.value as? String) == "Lovely tone" },
            "what was written, still there")
    }

    /// A reply the practice history couldn't take in says what to do
    /// next, and Try Again takes it in.
    @MainActor
    func testAReplyNotTakenInIsTakenInOnTryAgain() throws {
        // Arrange: this week's report reviewed, the first reply taken in
        // to be refused
        var library = FixtureLibrary(songs: ["Song A"])
        library.journal = .replyRefused
        let app = library.launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        XCTAssertTrue(reviewThisWeek(in: app).appears(within: 10), "the report is written")
        let notTakenIn =
            "This reply wasn’t taken in: your practice history couldn’t be read or saved. "
            + "Click Try Again to take it in."

        // Act: take in Ms. Lee's reply
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Take In a Reply to This Week’s Report"].click()

        // Assert: said, with Try Again
        let tryAgain = app.buttons["Try Again"]
        XCTAssertTrue(tryAgain.appears(within: 10), "it offers Try Again")
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", notTakenIn, notTakenIn)
            ).firstMatch.exists, "it says what went wrong, and what to do")

        // Act
        tryAgain.click()

        // Assert: taken in
        XCTAssertTrue(
            app.staticTexts["Reply Received"].appears(within: 10), "Try Again takes it in")
        app.buttons["OK"].click()
    }
}
