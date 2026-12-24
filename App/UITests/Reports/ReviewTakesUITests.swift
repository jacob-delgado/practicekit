import XCTest

/// The takes a report under review plays, heard under the sessions they
/// were recorded in.
final class ReviewTakesUITests: UITestCase {
    /// A session on Song 120 at full speed, the cold run and five clean,
    /// with a take of it recorded before it ends, which felt about right,
    /// its sound unreadable in review if `takesUnreadable`. A take is
    /// heard under the session it was recorded in.
    @MainActor
    private func practiceSong120RecordingATake(takesUnreadable: Bool = false) -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song 120"], takesUnreadable: takesUnreadable).launch()
        app.startSession("5 min", song: "Song 120")
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
        app.buttons["Clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        app.recordTheSongToItsEnd()
        app.finishSession()
        app.sheets.radioButtons["About Right"].click()
        app.sheets.buttons["Done"].click()
        return app
    }

    /// What the reviewer reads of a session, and the take they hear under
    /// it. A day of one session asks for one comment: a field for the
    /// session and another for the day asked the same thing twice. No
    /// comment takes the keyboard as the window opens.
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
        let field = review.textViews["Comment on \(today)"]
        XCTAssertTrue(field.appears(within: 5))
        XCTAssertEqual(
            review.textViews.matching(NSPredicate(format: "label BEGINSWITH 'Comment on'")).count,
            1)

        // Act: a key pressed, nothing clicked
        app.typeKey("q", modifierFlags: [])

        // Assert: no comment takes the keyboard as the window opens
        XCTAssertEqual(field.value as? String, "", "the day's comment left empty")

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

    /// A take whose sound can't be read says what to do next, with Try
    /// Again and the report to show in Finder: a report still copying or
    /// downloading reads once it is whole. ⌘Return stays Send Reply…'s,
    /// as the take's row may be out of sight, and Try Again failing again
    /// leaves the note said.
    @MainActor
    func testATakeThatCantBeReadSaysWhatToDo() throws {
        // Arrange: this week's report, its take unreadable, open for review
        let app = practiceSong120RecordingATake(takesUnreadable: true)
        let review = reviewThisWeek(in: app)
        let play = review.buttons["Play Song 120 take"]
        XCTAssertTrue(play.appears(within: 10), "the take listed")
        let said = review.staticTexts.matching(
            NSPredicate(
                format: "label BEGINSWITH %@ OR value BEGINSWITH %@",
                "This take's sound couldn't be read. If the report is still copying",
                "This take's sound couldn't be read. If the report is still copying")
        ).firstMatch

        // Act: play
        play.click()

        // Assert: what to do, and the buttons that do it, audited
        XCTAssertTrue(said.appears(within: 5), "said what to do")
        XCTAssertTrue(review.buttons["Try Again"].exists, "Try Again")
        XCTAssertTrue(review.buttons["Show Report in Finder"].exists, "Show Report in Finder")
        try app.auditAccessibility()

        // Act: ⌘Return, File › Send Reply…'s
        app.typeKey(.return, modifierFlags: .command)

        // Assert: Send Reply…'s panel, not the take tried again
        let panel = app.dialogs.firstMatch
        XCTAssertTrue(panel.appears(within: 5), "Send Reply…'s panel open")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(panel.disappears(within: 5), "the panel closed")

        // Act: Try Again
        review.buttons["Try Again"].click()

        // Assert: still unread, still said
        XCTAssertTrue(said.appears(within: 5), "still said what to do")
    }
}
