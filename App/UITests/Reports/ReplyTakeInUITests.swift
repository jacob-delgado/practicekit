import XCTest

/// A reviewer's reply taken into the journal, and what it says when it
/// can't be: Try Again only where trying again can work.
final class ReplyTakeInUITests: UITestCase {
    /// A reply the practice history couldn't be read for names who sent
    /// it, and Try Again adds it.
    @MainActor
    func testAReplyNotAddedForAFailedReadIsAddedOnTryAgain() throws {
        // Arrange: this week's report reviewed, the history's first read
        // for a reply to fail
        let app = launchReviewing(.replyReadFails)

        // Act: take in Ms. Lee's reply
        takeInTheReply(in: app)

        // Assert: said, with Try Again
        let alert = app.dialogs.firstMatch
        XCTAssertTrue(alert.buttons["Try Again"].appears(within: 10), "it offers Try Again")
        XCTAssertTrue(alert.staticTexts[Self.title].exists, "titled for what failed")
        XCTAssertTrue(
            said(
                "Your practice history couldn't be read, so Ms. Lee's reply wasn't added. The "
                    + "reply file is unchanged.", in: alert), "it says who sent what wasn't added")

        // Act
        alert.buttons["Try Again"].click()

        // Assert: added
        XCTAssertTrue(
            app.staticTexts["Reply Received"].appears(within: 10), "Try Again adds it")
        app.buttons["OK"].click()
    }

    /// A reply the practice history refuses offers no Try Again, which
    /// would be refused again, and says nothing changed.
    @MainActor
    func testAReplyTheHistoryRefusesOffersNoTryAgain() throws {
        // Arrange
        let app = launchReviewing(.replyRefused)

        // Act
        takeInTheReply(in: app)

        // Assert: said, with OK alone
        let alert = app.dialogs.firstMatch
        XCTAssertTrue(alert.buttons["OK"].appears(within: 10), "it says so")
        XCTAssertTrue(alert.staticTexts[Self.title].exists, "titled for what failed")
        XCTAssertTrue(
            said(
                "Ms. Lee's reply couldn't be added, and trying again won't help. Your practice "
                    + "history and the reply file are unchanged.", in: alert),
            "it says trying again won't help")
        XCTAssertFalse(alert.buttons["Try Again"].exists, "Try Again can't help")
        alert.buttons["OK"].click()
    }

    /// A reply whose save closes the practice history offers no Try Again
    /// of its own, which the closed history would fail: it names the
    /// window's, which opens the history again.
    @MainActor
    func testAReplyWhoseSaveClosesTheHistoryNamesTheWindowsTryAgain() throws {
        // Arrange
        let app = launchReviewing(.replyClosesTheJournal)

        // Act
        takeInTheReply(in: app)

        // Assert: said, with OK alone
        let alert = app.dialogs.firstMatch
        XCTAssertTrue(alert.buttons["OK"].appears(within: 10), "it says so")
        XCTAssertTrue(alert.staticTexts[Self.title].exists, "titled for what failed")
        XCTAssertTrue(
            said(
                "Your practice history isn't open, so Ms. Lee's reply wasn't added. Click Try "
                    + "Again in the PracticeKit window, then open the reply again.", in: alert),
            "it names the window's Try Again")
        XCTAssertFalse(alert.buttons["Try Again"].exists, "no Try Again of its own")

        // Act: OK
        alert.buttons["OK"].click()

        // Assert: the window's Try Again, on the closed history's screen
        let closed = app.staticTexts.matching(
            NSPredicate(
                format: "label == %@ OR value == %@", "Your Last Change Wasn't Saved",
                "Your Last Change Wasn't Saved")
        ).element(boundBy: 0)
        XCTAssertTrue(closed.appears(within: 10), "the window says the save failed")
        XCTAssertTrue(app.buttons["Try Again"].exists, "with its Try Again")
    }

    /// The title of every alert of a reply read but not added: the file
    /// opened, so not "Couldn't Open".
    private static let title = "Couldn't Add the Reply"

    /// The app launched with Song A, the journal set up as `journal`
    /// asks, and this week's report open for review.
    @MainActor
    private func launchReviewing(_ journal: JournalSetUp) -> XCUIApplication {
        var library = FixtureLibrary(songs: ["Song A"])
        library.journal = journal
        let app = library.launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        XCTAssertTrue(reviewThisWeek(in: app).appears(within: 10), "the report is written")
        return app
    }

    /// Takes in Ms. Lee's reply to this week's report, from the File menu.
    @MainActor
    private func takeInTheReply(in app: XCUIApplication) {
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Take In a Reply to This Week’s Report"].click()
    }

    /// Whether `element` shows `words`, as its label or value.
    @MainActor
    private func said(_ words: String, in element: XCUIElement) -> Bool {
        element.staticTexts.matching(
            NSPredicate(format: "label == %@ OR value == %@", words, words)
        ).firstMatch.exists
    }
}
