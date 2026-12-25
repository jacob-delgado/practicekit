import XCTest

/// Steps the review's UI tests share: on to a review, and answering it.
extension XCTestCase {
    /// A session on Song B saved, then 15 minutes on Song A, on to its
    /// review of Song B: a play-through, as Song B isn't learned yet.
    @MainActor
    func launchToTheReview() -> XCUIApplication {
        let app = launchAfterASessionOnSongB()
        planAPlayThroughOfSongB(in: app)
        startOnToThePlayThrough(in: app)
        return app
    }

    /// A session on Song B saved: the song practiced last.
    @MainActor
    func launchAfterASessionOnSongB() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A", "Song B"]).launch()
        app.startSession("5 min", song: "Song B")
        app.finishSession()
        app.sheets.buttons["Done"].click()
        return app
    }

    /// After Song B's session, on Today: 15 minutes planned on Song A,
    /// with a play-through of Song B, the review step of a song not yet
    /// learned.
    @MainActor
    func planAPlayThroughOfSongB(in app: XCUIApplication) {
        app.chooseSong("Song A")
        app.descendants(matching: .any)["15 min"].firstMatch.click()
    }

    /// Starts the play-through of Song B planned, and goes on to it.
    @MainActor
    func startOnToThePlayThrough(in app: XCUIApplication) {
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Stop Session"].appears(within: 10))
        for _ in 0..<3 { app.typeKey(.rightArrow, modifierFlags: .command) }
        let review = app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH 'Step 4 of 5'"))
        XCTAssertTrue(review.firstMatch.appears(within: 5))
        let prompt = NSPredicate(
            format: "label BEGINSWITH 'Play Song B once' OR value BEGINSWITH 'Play Song B once'")
        XCTAssertTrue(app.staticTexts.matching(prompt).firstMatch.appears(within: 5))
    }

    /// `song` learned, its last review stopped; a session on Song A, on to
    /// the review of `song`.
    @MainActor
    func launchToTheReviewOfALearnedSong(_ song: String = "Song B") -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A", song], reviewStopped: song).launch()
        app.chooseSong("Song A")
        app.descendants(matching: .any)["15 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Stop Session"].appears(within: 10))
        let prompt = app.staticTexts.matching(
            NSPredicate.text(beginning: "Play \(song) once with the band"))
        for _ in 0..<6 where !prompt.firstMatch.appears(within: 1) {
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
        XCTAssertTrue(fewer.appears(within: 5))
        for _ in 0..<4 { fewer.click() }
        XCTAssertTrue(app.staticTexts["Your 11-minute plan"].appears(within: 5))
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Stop Session"].appears(within: 10))
        for _ in 0..<7 { app.typeKey(.rightArrow, modifierFlags: .command) }
        let step = app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH 'Step 8 of 9'"))
        XCTAssertTrue(step.firstMatch.appears(within: 5))
        return app
    }

    /// Waits for the question showing to take answers: its buttons enable
    /// a moment after it appears, so a press meant for the run doesn't
    /// answer it.
    @MainActor
    func waitToAnswer(_ button: XCUIElement) {
        XCTAssertTrue(button.satisfies(within: 5) { $0.isEnabled })
    }

    /// 15 minutes on Song Long Parts, a verse and a chorus marked, with
    /// the warm-up, a scale and chord changes, on to its play-through:
    /// the time to play it whole.
    @MainActor
    func launchToThePlayThroughOfSongLongParts() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song Long Parts"]).launch()
        app.chooseSong("Song Long Parts")
        app.chooseDrill("Warm-up")
        app.chooseDrill("Scale")
        app.chooseDrill("Chord changes")
        app.descendants(matching: .any)["15 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(
            app.groups["PlayerBar"].buttons["Stop Session"].appears(within: 10),
            "the session started")
        let prompt = app.staticTexts.matching(
            NSPredicate.text(beginning: "Play Song Long Parts once"))
        for _ in 0..<12 where !prompt.firstMatch.appears(within: 1) {
            app.typeKey(.rightArrow, modifierFlags: .command)
        }
        XCTAssertTrue(prompt.firstMatch.exists, "on the play-through")
        return app
    }

    /// Renames the Verse on the player showing, `name`.
    @MainActor
    func renameTheVerse(to name: String, in app: XCUIApplication) {
        let verse = app.buttons.matching(NSPredicate.text(beginning: "Verse, ")).firstMatch
        XCTAssertTrue(verse.appears(within: 10))
        // Near its start: where the player is narrow, beside a session's
        // steps, the next short section's band lies over its end.
        verse.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).click()
        // Once the Verse's own buttons show: a click as they appear can
        // miss.
        let section = app.groups["Section"]
        XCTAssertTrue(
            section.staticTexts.matching(NSPredicate.text(beginning: "Verse")).firstMatch
                .appears(within: 5))
        section.buttons["Rename…"].click()
        XCTAssertTrue(app.sheets.staticTexts["Rename Section"].appears(within: 5))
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
