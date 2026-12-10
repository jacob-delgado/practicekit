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
                "label BEGINSWITH 'Once through: clean' OR value BEGINSWITH 'Once through: clean'")
        XCTAssertTrue(app.staticTexts.matching(clean).firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Go on with Next Step (⌘→)."].exists)
        XCTAssertFalse(app.buttons["Clean"].exists)
    }
}
