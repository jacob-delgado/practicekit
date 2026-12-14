import XCTest

/// The Session Saved summary: what the session did, in words a teacher
/// reads.
final class SessionSummaryUITests: UITestCase {
    /// Along the way, the coach says the cold run with its tempo, and so
    /// does the summary.
    @MainActor
    func testTheSummarySaysTheTempoTheMostCleanInARowHeld() throws {
        // Arrange: a session on Song 120, loaded at full speed
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession("5 min", song: "Song 120")
        XCTAssertTrue(
            app.staticTexts["100%"].appears(within: 10), "the song at full speed")

        // Act: the cold run
        app.buttons["Clean"].click()

        // Assert: the coach says it with its tempo
        let said = "Cold run: clean at full speed (120 BPM)"
        XCTAssertTrue(app.staticTexts[said].appears(within: 5), said)

        // Act: three clean, then finish
        for _ in 0..<3 { app.typeKey(.return, modifierFlags: []) }
        app.finishSession()

        // Assert: how many, at what tempo, and what passes; not the song's
        // name, as the whole sheet is about it; and the cold run, as the
        // coach said it
        let held = "3 at full speed (120 BPM); 5 in a row passes"
        XCTAssertTrue(
            app.sheets.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", held, held)
            ).firstMatch.appears(within: 10))
        XCTAssertTrue(
            app.sheets.staticTexts["Clean at full speed (120 BPM)"].exists,
            "the summary's cold run, with its tempo")
    }

    @MainActor
    func testEscapeClosesTheSummaryAsDoneDoes() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession("5 min", song: "Song A")
        app.finishSession()

        // Act
        app.typeKey(.escape, modifierFlags: [])

        // Assert
        XCTAssertTrue(app.sheets.buttons["Done"].disappears(within: 5))
    }

    /// Session Saved finds the session's song to mark in the library,
    /// not in the player (`SessionPresentation`): here the session stops
    /// on the Play screen, the rig, which shows no song. Along the way,
    /// the rating says only to keep the song, its last cold run needed
    /// played.
    @MainActor
    func testTheColdRunThatMakesTheSongLearnedOffersToMarkIt() throws {
        // Arrange: Song 120 held at full speed, then played alone once;
        // today's cold run played alone at full speed too
        let app = FixtureLibrary(
            songs: ["Song 120"], heldAtFullSpeed: ("Song 120", 120), playedAloneYesterday: true
        ).launch()
        app.startSession("5 min", song: "Song 120")
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "the song loaded")
        XCTAssertTrue(app.buttons["Bring the Guitar Back"].appears(within: 5), "set up")
        app.buttons["Clean"].click()

        // Act: over to the Play screen, and the session stopped there
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.checkBoxes["Drive pedal"].appears(within: 5))
        app.stopSession()

        // Assert: the song learned, and still the summary's to mark
        let learned =
            "That was the last cold run needed: you can play Song 120. Play it now and then so it stays."
        XCTAssertTrue(
            app.sheets.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", learned, learned)
            ).firstMatch.appears(within: 5))
        XCTAssertTrue(
            app.sheets.buttons["Mark as Able to Play"].exists,
            "Mark offered, though the session stopped away from its song")

        // Act: rated About Right
        app.sheets.radioButtons["About Right"].click()

        // Assert: keeping it is what's left, not the cold run just played
        let next = "Next time, play it at full speed now and then so it stays."
        XCTAssertTrue(
            app.sheets.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", next, next)
            ).firstMatch.appears(within: 5))

        // Act: marked
        app.sheets.buttons["Mark as Able to Play"].click()

        // Assert: marked, and said so in place of the button
        XCTAssertTrue(app.sheets.buttons["Mark as Able to Play"].disappears(within: 5))
        let marked = app.sheets.staticTexts.matching(
            NSPredicate(
                format: "label == %@ OR value == %@", "Marked as Able to Play",
                "Marked as Able to Play"))
        XCTAssertTrue(marked.firstMatch.exists, "said marked, in place of the button")
    }

    @MainActor
    func testTheRatingSuggestsTheTempoForNextTime() throws {
        // Arrange: Song 120 at full speed, the cold run and three clean, not
        // passed
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession("5 min", song: "Song 120")
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
        app.buttons["Clean"].click()
        for _ in 0..<3 { app.typeKey(.return, modifierFlags: []) }
        app.finishSession()

        // Act
        app.sheets.radioButtons["Too Hard"].click()

        // Assert: a tenth slower, as a share of the song's full speed
        XCTAssertTrue(
            app.sheets.staticTexts["Next time, start at 108 BPM."].appears(within: 5))
    }
}
