import XCTest

/// Steps the review's UI tests share: on to a review, and answering it.
extension XCTestCase {
    /// A session on Song B saved, then 15 minutes on Song A, on to its
    /// review of Song B.
    @MainActor
    func launchToTheReview() -> XCUIApplication {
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

    /// `song` learned, its last review stopped; a session on Song A, on to
    /// the review of `song`.
    @MainActor
    func launchToTheReviewOfALearnedSong(_ song: String = "Song B") -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A", song], reviewStopped: song).launch()
        app.chooseSong("Song A")
        app.descendants(matching: .any)["15 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Stop Session"].waitForExistence(timeout: 10))
        let prompt = app.staticTexts.matching(
            NSPredicate.text(beginning: "Play \(song) once with the band"))
        for _ in 0..<6 where !prompt.firstMatch.waitForExistence(timeout: 1) {
            app.typeKey(.rightArrow, modifierFlags: .command)
        }
        XCTAssertTrue(prompt.firstMatch.exists)
        return app
    }

    /// The app on the play-through of Song Long Parts, a verse and a
    /// chorus marked, in 11 minutes of everything: two minutes, time for
    /// one part.
    @MainActor
    func launchToAOnePartPlayThrough() -> XCUIApplication {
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

    /// Waits for the question showing to take answers: its buttons enable
    /// a moment after it appears, so a press meant for the run doesn't
    /// answer it.
    @MainActor
    func waitToAnswer(_ button: XCUIElement) {
        let enabled = expectation(
            for: NSPredicate(format: "isEnabled == true"), evaluatedWith: button)
        wait(for: [enabled], timeout: 5)
    }

    /// Renames the Verse on the player showing, `name`.
    @MainActor
    func renameTheVerse(to name: String, in app: XCUIApplication) {
        let verse = app.buttons.matching(NSPredicate.text(beginning: "Verse, ")).firstMatch
        XCTAssertTrue(verse.waitForExistence(timeout: 10))
        // Near its start: where the player is narrow, beside a session's
        // steps, the next short section's band lies over its end.
        verse.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).click()
        // Once the Verse's own buttons show: a click as they appear can
        // miss.
        let section = app.groups["Section"]
        XCTAssertTrue(
            section.staticTexts.matching(NSPredicate.text(beginning: "Verse")).firstMatch
                .waitForExistence(timeout: 5))
        // Once more if no sheet came: on a slow runner the band's buttons
        // can still be settling, and the first click lands on none (CI,
        // 2026-12-11). With the sheet up, a second click reaches nothing.
        let rename = section.buttons["Rename…"]
        let sheetTitle = app.sheets.staticTexts["Rename Section"]
        rename.click()
        if !sheetTitle.waitForExistence(timeout: 3) { rename.click() }
        XCTAssertTrue(sheetTitle.waitForExistence(timeout: 5))
        app.sheets.textFields.firstMatch.click()
        app.typeKey("a", modifierFlags: .command)
        app.typeText(name)
        app.sheets.buttons["Save"].click()
    }
}

extension NSPredicate {
    /// The label or value of a text beginning `prefix`, as macOS reports
    /// either.
    static func text(beginning prefix: String) -> NSPredicate {
        NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", prefix, prefix)
    }
}
