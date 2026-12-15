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
    /// its days, in a library made with `replies` unreadable or not.
    @MainActor
    private func writeACommentInReview(repliesUnreadable: Bool = false) -> Writing {
        let app = FixtureLibrary(songs: ["Song A"], repliesUnreadable: repliesUnreadable).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Review This Week’s Report"].click()
        let review = app.windows.matching(NSPredicate(format: "title BEGINSWITH 'Review'"))
            .firstMatch
        let open = review.buttons["Comment on All These Days…"]
        XCTAssertTrue(open.appears(within: 10))
        open.click()
        let field = review.textFields["Comment on all these days"]
        XCTAssertTrue(field.appears(within: 5))
        app.typeText("Lovely tone")
        XCTAssertTrue(field.satisfies(within: 5) { ($0.value as? String) == "Lovely tone" })
        return Writing(app: app, review: review, field: field)
    }

    /// Kept as the window closes, nothing asked, and the report opened
    /// again goes on from it.
    @MainActor
    func testAReplyNotSentIsKeptAsItsWindowCloses() throws {
        // Arrange
        let writing = writeACommentInReview()
        let (app, review, field) = (writing.app, writing.review, writing.field)

        // Act: close the window, then open the report again
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(review.disappears(within: 5), "closed, nothing asked")
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Review This Week’s Report"].click()

        // Assert
        XCTAssertTrue(
            field.satisfies(within: 10) { ($0.value as? String) == "Lovely tone" },
            "the reply goes on from the draft")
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
}
