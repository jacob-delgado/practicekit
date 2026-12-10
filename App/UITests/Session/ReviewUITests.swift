import XCTest

/// The review: planned the minutes its song takes, then one run through a
/// song played before, rated Clean or Miss, and for a miss, whether it
/// kept going, on the same two keys.
final class ReviewUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// A session on Song B saved, then 15 minutes on Song A, on to its
    /// review of Song B.
    @MainActor
    private func launchToTheReview() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A", "Song B"]).launch()
        app.startSession("5 min", song: "Song B")
        app.finishSession()
        app.sheets.buttons["Done"].click()
        app.chooseSong("Song A")
        app.descendants(matching: .any)["15 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Stop Session"].waitForExistence(timeout: 10))
        for _ in 0..<3 { app.typeKey(.rightArrow, modifierFlags: .command) }
        let review = app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH 'Step 4 of 5'"))
        XCTAssertTrue(review.firstMatch.waitForExistence(timeout: 5))
        let prompt = NSPredicate(
            format: "label BEGINSWITH 'Play Song B once' OR value BEGINSWITH 'Play Song B once'")
        XCTAssertTrue(app.staticTexts.matching(prompt).firstMatch.waitForExistence(timeout: 5))
        return app
    }

    /// Waits for the question showing to take answers: its buttons enable
    /// a moment after it appears, so a press meant for the run doesn't
    /// answer it.
    @MainActor
    private func waitToAnswer(_ button: XCUIElement) {
        let enabled = expectation(
            for: NSPredicate(format: "isEnabled == true"), evaluatedWith: button)
        wait(for: [enabled], timeout: 5)
    }

    @MainActor
    func testThePlayThroughIsPlannedTheMinutesItsSongTakes() throws {
        // Arrange: a song just over a minute long, and everything else
        // chosen, which leaves its play-through two minutes
        let app = FixtureLibrary(songs: ["Song Long"]).launch()
        app.chooseSong("Song Long")
        app.chooseDrill("Warm-up")
        app.chooseDrill("Scale")
        app.chooseDrill("Chord changes")

        // Act
        app.descendants(matching: .any)["15 min"].firstMatch.click()

        // Assert: its length rounded up and a minute to set up, three
        XCTAssertTrue(app.staticTexts["Your 15-minute plan"].waitForExistence(timeout: 5))
        let tile = NSPredicate(
            format: "label BEGINSWITH %@ OR value BEGINSWITH %@", "Play-through, 3 minutes",
            "Play-through, 3 minutes")
        XCTAssertTrue(app.staticTexts.matching(tile).firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testAReviewTooShortForItsSongPlaysOnePart() throws {
        // Arrange: 11 minutes of everything on a song just over a minute
        // long, a verse and a chorus marked, whose play-through has two
        // minutes and its song's reps none to spare
        let app = FixtureLibrary(songs: ["Song Long Parts"]).launch()
        app.chooseSong("Song Long Parts")
        app.chooseDrill("Warm-up")
        app.chooseDrill("Scale")
        app.chooseDrill("Chord changes")
        app.descendants(matching: .any)["15 min"].firstMatch.click()
        app.descendants(matching: .any)["Other"].firstMatch.click()
        let fewer = app.buttons["Fewer Minutes"]
        XCTAssertTrue(fewer.waitForExistence(timeout: 5))
        for _ in 0..<4 { fewer.click() }
        XCTAssertTrue(app.staticTexts["Your 11-minute plan"].waitForExistence(timeout: 5))
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Stop Session"].waitForExistence(timeout: 10))

        // Act: on to the play-through
        for _ in 0..<7 { app.typeKey(.rightArrow, modifierFlags: .command) }

        // Assert: the first part, looped from the bar before
        let step = app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH 'Step 8 of 9'"))
        XCTAssertTrue(step.firstMatch.waitForExistence(timeout: 5))
        let prompt = NSPredicate(
            format: "label BEGINSWITH %@ OR value BEGINSWITH %@",
            "This step has time for one part of Song Long Parts: the Verse",
            "This step has time for one part of Song Long Parts: the Verse")
        XCTAssertTrue(app.staticTexts.matching(prompt).firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Loop the Verse"].exists)

        // Act: a miss that kept going
        app.typeKey(.delete, modifierFlags: [])
        XCTAssertTrue(
            app.staticTexts["Did you keep going to the end?"].waitForExistence(timeout: 5))
        waitToAnswer(app.buttons["Kept Going"])
        app.typeKey(.return, modifierFlags: [])

        // Assert: not asked where, as it slipped in the one part played
        XCTAssertTrue(
            app.staticTexts["You kept going: that's the skill."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Where did it slip first?"].exists)
    }

    @MainActor
    func testAMissedRunIsAskedIfItKeptGoingOnTheSameKeys() throws {
        // Arrange
        let app = launchToTheReview()

        // Act: Miss
        app.typeKey(.delete, modifierFlags: [])

        // Assert: asked, Return and Delete answering it
        XCTAssertTrue(
            app.staticTexts["Did you keep going to the end?"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Kept Going"].exists && app.buttons["Stopped"].exists)
        app.menuBars.menuBarItems["Session"].click()
        XCTAssertTrue(app.menuItems["Kept Going"].exists && app.menuItems["Stopped"].exists)
        app.typeKey(.escape, modifierFlags: [])
        try app.auditAccessibility()

        // Act: Return, kept going
        waitToAnswer(app.buttons["Kept Going"])
        app.typeKey(.return, modifierFlags: [])

        // Assert: what it means, and what comes next, counted again
        XCTAssertTrue(
            app.staticTexts["You kept going: that's the skill."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Clean"].exists && app.buttons["Miss"].exists)
    }

    @MainActor
    func testACleanRunIsAllTheReviewAsks() throws {
        // Arrange
        let app = launchToTheReview()

        // Act: Clean
        app.typeKey(.return, modifierFlags: [])

        // Assert: on to the next step, no run left to count
        let clean = NSPredicate(
            format:
                "(label BEGINSWITH 'Once through' AND label ENDSWITH ': clean') "
                + "OR (value BEGINSWITH 'Once through' AND value ENDSWITH ': clean')")
        XCTAssertTrue(app.staticTexts.matching(clean).firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Go on with Next Step (⌘→)."].exists)
        XCTAssertFalse(app.buttons["Clean"].exists)
    }
}
