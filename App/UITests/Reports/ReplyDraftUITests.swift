import XCTest

/// A reply as it is written, kept as a Mac app keeps a draft: closing its
/// window or quitting asks nothing, and only what this Mac couldn't keep
/// is asked about.
final class ReplyDraftUITests: UITestCase {
    /// The app, its review window, and the comment field written in.
    private struct Writing {
        let app: XCUIApplication
        let review: XCUIElement
        let field: XCUIElement
    }

    /// This week's report open for review, "Lovely tone" written on all
    /// its days, in a library made with `replies` unreadable or not, the
    /// first reply sent going where it can't be saved or not, and with
    /// `people` besides the first.
    @MainActor
    private func writeACommentInReview(
        repliesUnreadable: Bool = false, replySaveFails: Bool = false, people: [String] = []
    ) -> Writing {
        var library = FixtureLibrary(
            songs: ["Song A"], people: people, repliesUnreadable: repliesUnreadable)
        library.replySaveFails = replySaveFails
        let app = library.launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Review This Week’s Report"].click()
        let review = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Review'"))
            .firstMatch
        let open = review.buttons["Comment on All These Days…"]
        XCTAssertTrue(open.appears(within: 10))
        open.click()
        let field = review.textViews["Comment on all these days"]
        XCTAssertTrue(field.appears(within: 5))
        app.typeText("Lovely tone")
        XCTAssertTrue(field.satisfies(within: 5) { ($0.value as? String) == "Lovely tone" })
        return Writing(app: app, review: review, field: field)
    }

    /// Kept as the window closes, nothing asked, and the report opened
    /// again goes on from it. Along the way, Return in a comment starts
    /// a second line, sending nothing, and ⌘Return, File › Send
    /// Reply…'s, sends.
    @MainActor
    func testAReplyNotSentIsKeptAsItsWindowCloses() throws {
        // Arrange
        let writing = writeACommentInReview()
        let (app, review, field) = (writing.app, writing.review, writing.field)
        let twoLines = "Lovely tone\nSecond line"

        // Act: Return, then a second line
        app.typeKey(.return, modifierFlags: [])
        app.typeText("Second line")

        // Assert: both lines, nothing sent
        XCTAssertTrue(
            field.satisfies(within: 5) { ($0.value as? String) == twoLines },
            "Return starts a second line")
        XCTAssertFalse(app.dialogs.firstMatch.exists, "Send Reply… not opened")

        // Act: ⌘Return
        app.typeKey(.return, modifierFlags: .command)

        // Assert: Send Reply…'s panel
        let panel = app.dialogs.firstMatch
        XCTAssertTrue(panel.appears(within: 5), "⌘Return opens Send Reply…")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(panel.disappears(within: 5), "the panel closed")

        // Act: close the window, then open the report again
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(review.disappears(within: 5), "closed, nothing asked")
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Review This Week’s Report"].click()

        // Assert: the draft
        XCTAssertTrue(
            field.satisfies(within: 10) { ($0.value as? String) == twoLines },
            "the reply goes on from the draft")
    }

    /// A reply that couldn't be saved where it was sent says so, and
    /// Choose Another Place… asks where again.
    @MainActor
    func testAReplyThatCouldntBeSavedOffersAnotherPlace() throws {
        // Arrange: the first reply sent goes where it can't be saved
        let app = writeACommentInReview(replySaveFails: true).app
        let notSaved =
            "The reply couldn’t be saved in that place. Choose another place to save it."

        // Act: send it
        app.typeKey(.return, modifierFlags: .command)

        // Assert: said, offering another place
        let another = app.buttons["Choose Another Place…"]
        XCTAssertTrue(another.appears(within: 10), "it offers Choose Another Place…")
        XCTAssertTrue(app.staticTexts["Couldn’t Save the Reply"].exists, "titled for it")
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", notSaved, notSaved)
            ).firstMatch.exists, "it says what went wrong, and what to do")

        // Act
        another.click()

        // Assert: the panel asks where
        XCTAssertTrue(another.disappears(within: 5), "the alert closes")
        let panel = app.dialogs.firstMatch
        XCTAssertTrue(panel.appears(within: 5), "Send Reply…'s panel asks where again")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(panel.disappears(within: 5), "the panel closed")
    }

    /// Kept at Quit, as it is when its window closes: Quit asks nothing
    /// about it.
    @MainActor
    func testQuittingWithAReplyNotSentKeepsItUnasked() throws {
        // Arrange
        let app = writeACommentInReview().app

        // Act
        app.typeKey("q", modifierFlags: .command)

        // Assert: quit, unasked
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10), "quit")
        XCTAssertFalse(app.dialogs.firstMatch.exists, "nothing asked")
    }

    /// One this Mac couldn't keep is said in the window, and closing it
    /// asks first: Escape keeps the window open with the reply, and Return
    /// closes nothing, the question having no default button.
    @MainActor
    func testClosingWithAReplyThisMacCouldntKeepAsksFirst() throws {
        // Arrange: where the replies can't be kept
        let writing = writeACommentInReview(repliesUnreadable: true)
        let (app, review, field) = (writing.app, writing.review, writing.field)
        let notKept = "This Mac couldn't keep your reply"
        XCTAssertTrue(
            review.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", notKept, notKept)
            ).firstMatch.appears(within: 5), "said in the window")

        // Act: close
        app.typeKey("w", modifierFlags: .command)

        // Assert: asked, and Escape keeps the window and the reply
        let closeAnyway = app.buttons["Close Anyway"]
        XCTAssertTrue(closeAnyway.appears(within: 5), "asked")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(closeAnyway.disappears(within: 5), "Escape answers")
        XCTAssertTrue(review.exists, "Escape keeps the window")
        XCTAssertEqual(field.value as? String, "Lovely tone", "and the reply")

        // Act: close again, and Return
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(closeAnyway.appears(within: 5), "asked again")
        app.typeKey(.return, modifierFlags: [])

        // Assert: Return closes nothing, as losing the reply takes a click
        XCTAssertTrue(closeAnyway.stays(for: 2), "Return leaves the question asked")
        XCTAssertTrue(review.exists, "and the window open")
    }

    /// Each reviewer's reply is their own: someone else chosen sees theirs,
    /// blank, said to be theirs, and the first chosen again sees what they
    /// wrote, so nothing is ever sent under someone else's name. Which
    /// copy is whose is ReplyPerReviewerTests'; the window following the
    /// person menu is the glue.
    @MainActor
    func testSomeoneElseChosenWritesTheirOwnReply() throws {
        // Arrange: Alex's comment written
        let writing = writeACommentInReview(people: ["Alex"])
        let (app, review, field) = (writing.app, writing.review, writing.field)
        let menu = personMenu(in: app)
        waitUntil(menu, reads: "Who's practicing: Alex")
        let first = NSFullUserName().split(separator: " ").first.map(String.init) ?? "Me"

        bringForward(in: app) { menu.isHittable }

        // Act: the first person chosen
        menu.click()
        app.popovers.buttons[first].click()
        waitUntil(menu, reads: "Who's practicing: \(first)")

        // Assert: their reply, blank, said to be theirs
        let theirs = "This is \(first)'s reply."
        XCTAssertTrue(
            review.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", theirs, theirs)
            ).firstMatch.appears(within: 5), "said to be \(first)'s")
        XCTAssertTrue(review.buttons["Comment on All These Days…"].exists, "nothing written")
        XCTAssertFalse(field.exists, "Alex's comment not theirs")

        // Act: Alex chosen again
        menu.click()
        app.popovers.buttons["Alex"].click()
        waitUntil(menu, reads: "Who's practicing: Alex")

        // Assert: Alex's reply as Alex wrote it
        XCTAssertTrue(
            field.satisfies(within: 10) { ($0.value as? String) == "Lovely tone" },
            "Alex's comment kept")
    }
}
