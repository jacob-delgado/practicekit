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

    /// The app on the play-through of Song Long Parts, a verse and a
    /// chorus marked, in 11 minutes of everything: two minutes, time for
    /// one part.
    @MainActor
    private func launchToAOnePartPlayThrough() -> XCUIApplication {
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
        for _ in 0..<7 { app.typeKey(.rightArrow, modifierFlags: .command) }
        let step = app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH 'Step 8 of 9'"))
        XCTAssertTrue(step.firstMatch.waitForExistence(timeout: 5))
        return app
    }

    @MainActor
    func testAReviewTooShortForItsSongPlaysOnePart() throws {
        // Act: 11 minutes of everything on a song just over a minute
        // long, a verse and a chorus marked, whose play-through has two
        // minutes and its song's reps none to spare; on to it
        let app = launchToAOnePartPlayThrough()

        // Assert: the first part, looped from the bar before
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
        XCTAssertFalse(app.staticTexts["Where did it slip?"].exists)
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
    func testAMissOnAnotherScreenIsAnsweredFromThere() throws {
        // Arrange: on the review, then over to Play, as a pedal leaves it
        let app = launchToTheReview()
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.checkBoxes["Drive pedal"].waitForExistence(timeout: 5))

        // Act: Miss, and once the question takes answers, Return
        app.typeKey(.delete, modifierFlags: [])
        waitToAnswer(app.menuItems["Kept Going"])
        app.typeKey(.return, modifierFlags: [])
        app.outlines["Songs"].staticTexts["Today"].click()

        // Assert: it kept going
        XCTAssertTrue(
            app.staticTexts["You kept going: that's the skill."].waitForExistence(timeout: 5))
    }

    /// The label or value of a text beginning `prefix`, as macOS reports
    /// either.
    private static func text(beginning prefix: String) -> NSPredicate {
        NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", prefix, prefix)
    }

    @MainActor
    func testAPartsRunMarkedOnAnotherScreenKeepsItsPart() throws {
        // Arrange: on the play-through of one part, the Verse, then over
        // to Play
        let app = launchToAOnePartPlayThrough()
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.checkBoxes["Drive pedal"].waitForExistence(timeout: 5))

        // Act: a miss that kept going, and back
        app.typeKey(.delete, modifierFlags: [])
        waitToAnswer(app.menuItems["Kept Going"])
        app.typeKey(.return, modifierFlags: [])
        app.outlines["Songs"].staticTexts["Today"].click()

        // Assert: it slipped in the Verse, the one part it played
        XCTAssertTrue(
            app.staticTexts.matching(
                Self.text(beginning: "Only that first run counts. Loop the Verse")
            ).firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testAPartRenamedOnTheStepIsTheOneMarkedOnAnotherScreen() throws {
        // Arrange: on the play-through of one part, the Verse, renamed
        // the Intro there, then over to Play
        let app = launchToAOnePartPlayThrough()
        app.buttons.matching(Self.text(beginning: "Verse, ")).firstMatch.click()
        app.buttons["Rename…"].click()
        XCTAssertTrue(app.sheets.staticTexts["Rename Section"].waitForExistence(timeout: 5))
        app.sheets.textFields.firstMatch.click()
        app.typeKey("a", modifierFlags: .command)
        app.typeText("Intro")
        app.sheets.buttons["Save"].click()
        XCTAssertTrue(
            app.staticTexts.matching(
                Self.text(
                    beginning: "This step has time for one part of Song Long Parts: the Intro")
            ).firstMatch.waitForExistence(timeout: 5))
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.checkBoxes["Drive pedal"].waitForExistence(timeout: 5))

        // Act: a miss that kept going, and back
        app.typeKey(.delete, modifierFlags: [])
        waitToAnswer(app.menuItems["Kept Going"])
        app.typeKey(.return, modifierFlags: [])
        app.outlines["Songs"].staticTexts["Today"].click()

        // Assert: it slipped in the part as named when it was played
        XCTAssertTrue(
            app.staticTexts.matching(
                Self.text(beginning: "Only that first run counts. Loop the Intro")
            ).firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testAStoppedRunAsksWhereThenLoopsThePartThenTheSongOnceMore() throws {
        // Arrange: the play-through of a song with a verse and a chorus
        // marked, with the time to play it whole
        let app = FixtureLibrary(songs: ["Song Long Parts"]).launch()
        app.chooseSong("Song Long Parts")
        app.chooseDrill("Warm-up")
        app.chooseDrill("Scale")
        app.chooseDrill("Chord changes")
        app.descendants(matching: .any)["15 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Stop Session"].waitForExistence(timeout: 10))
        let prompt = app.staticTexts.matching(Self.text(beginning: "Play Song Long Parts once"))
        for _ in 0..<12 where !prompt.firstMatch.waitForExistence(timeout: 1) {
            app.typeKey(.rightArrow, modifierFlags: .command)
        }
        XCTAssertTrue(prompt.firstMatch.exists)

        // Act: Miss, and it stopped
        app.typeKey(.delete, modifierFlags: [])
        waitToAnswer(app.buttons["Stopped"])
        app.typeKey(.delete, modifierFlags: [])

        // Assert: asked where, each part a button and a key
        XCTAssertTrue(app.staticTexts["Where did it slip?"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Verse"].exists && app.buttons["Chorus"].exists)
        app.menuBars.menuBarItems["Session"].click()
        XCTAssertTrue(app.menuItems["Verse"].exists && app.menuItems["Chorus"].exists)
        app.typeKey(.escape, modifierFlags: [])
        waitToAnswer(app.buttons["Chorus"])
        try app.auditAccessibility()

        // Act: 2, the Chorus
        app.typeKey("2", modifierFlags: [])

        // Assert: the run says where it slipped, and the loop is offered
        let line = NSPredicate(
            format: "label CONTAINS %@ OR value CONTAINS %@", "slipped in the Chorus",
            "slipped in the Chorus")
        XCTAssertTrue(app.staticTexts.matching(line).firstMatch.waitForExistence(timeout: 5))
        let loop = app.buttons.matching(Self.text(beginning: "Loop the Chorus")).firstMatch
        XCTAssertTrue(loop.exists)

        // Act: the loop, held 3 clean in a row
        loop.click()
        for _ in 0..<3 { app.typeKey(.return, modifierFlags: []) }

        // Assert: the song once more, set up as the run was
        let onceMore = app.staticTexts.matching(
            Self.text(beginning: "3 clean in a row on the Chorus: it holds."))
        XCTAssertTrue(onceMore.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(
            app.buttons.matching(Self.text(beginning: "Play the Whole Song")).firstMatch.exists)
        try app.auditAccessibility()

        // Act: clean once more
        app.typeKey(.return, modifierFlags: [])

        // Assert: the step is done
        XCTAssertTrue(
            app.staticTexts["Once more: clean. Go on with Next Step (⌘→)."]
                .waitForExistence(timeout: 5))
    }

    @MainActor
    func testALearnedSongStoppedAgainIsOfferedBackToWorkingOn() throws {
        // Arrange: Song B learned, its last review stopped; a session on
        // Song A, on to Song B's review
        let app = FixtureLibrary(songs: ["Song A", "Song B"], reviewStopped: "Song B").launch()
        app.chooseSong("Song A")
        app.descendants(matching: .any)["15 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Stop Session"].waitForExistence(timeout: 10))
        let prompt = app.staticTexts.matching(
            Self.text(beginning: "Play Song B once with the band"))
        for _ in 0..<6 where !prompt.firstMatch.waitForExistence(timeout: 1) {
            app.typeKey(.rightArrow, modifierFlags: .command)
        }
        XCTAssertTrue(prompt.firstMatch.exists)

        // Act: Miss, and it stopped again
        app.typeKey(.delete, modifierFlags: [])
        waitToAnswer(app.buttons["Stopped"])
        app.typeKey(.delete, modifierFlags: [])

        // Assert: offered back to Working On
        let fading =
            "Song B is fading: it stopped in its last 2 reviews. Move it back to Working On?"
        XCTAssertTrue(app.staticTexts[fading].waitForExistence(timeout: 5))
        try app.auditAccessibility()

        // Act
        app.buttons["Move to Working On"].click()

        // Assert
        XCTAssertTrue(app.staticTexts["Song B is back in Working On."].waitForExistence(timeout: 5))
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
