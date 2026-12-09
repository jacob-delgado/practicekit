import XCTest

/// The Session Saved summary: what the session did, in words a teacher
/// reads.
final class SessionSummaryUITests: XCTestCase {
    @MainActor
    func testTheSummarySaysTheTempoTheMostCleanInARowHeld() throws {
        // Arrange: a session on Song 120 at full speed: the cold run, then
        // three clean
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession("5 min", song: "Song 120")
        XCTAssertTrue(app.buttons["Clean"].waitForExistence(timeout: 10))
        app.buttons["Clean"].click()
        for _ in 0..<3 { app.typeKey(.return, modifierFlags: []) }

        // Act
        app.finishSession()

        // Assert: how many, at what tempo, and what passes; not the song's
        // name, as the whole sheet is about it
        let held = "3 at full speed (120 BPM); 5 in a row passes"
        XCTAssertTrue(
            app.sheets.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", held, held)
            ).firstMatch.waitForExistence(timeout: 10))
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
        XCTAssertTrue(app.sheets.buttons["Done"].waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testTheColdRunThatMakesTheSongLearnedOffersToMarkIt() throws {
        // Arrange: Song 120 held at full speed, then played alone once;
        // today's cold run played alone at full speed too
        let app = FixtureLibrary(
            songs: ["Song 120"], heldAtFullSpeed: ("Song 120", 120), playedAloneYesterday: true
        ).launch()
        app.startSession("5 min", song: "Song 120")
        XCTAssertTrue(app.staticTexts["100%"].waitForExistence(timeout: 10), "the song loaded")
        app.buttons["Set Full Speed, Guitar Off"].click()
        XCTAssertTrue(app.buttons["Set Full Speed, Guitar Off"].waitForNonExistence(timeout: 5))
        app.buttons["Clean"].click()
        app.finishSession()
        let learned =
            "That was the last cold run needed: you can play Song 120. Play it now and then so it stays."
        XCTAssertTrue(
            app.sheets.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", learned, learned)
            ).firstMatch.waitForExistence(timeout: 5))

        // Act
        app.sheets.buttons["Mark as Able to Play"].click()

        // Assert: marked, and said so in place of the button
        XCTAssertTrue(app.sheets.buttons["Mark as Able to Play"].waitForNonExistence(timeout: 5))
        let marked = app.sheets.staticTexts.matching(
            NSPredicate(
                format: "label == %@ OR value == %@", "Marked as Able to Play",
                "Marked as Able to Play"))
        XCTAssertTrue(marked.firstMatch.exists)
    }

    @MainActor
    func testTheRatingAfterTheLastColdRunNeededSaysOnlyToKeepIt() throws {
        // Arrange: the cold run that makes Song 120 learned, played alone at
        // full speed, and the session finished
        let app = FixtureLibrary(
            songs: ["Song 120"], heldAtFullSpeed: ("Song 120", 120), playedAloneYesterday: true
        ).launch()
        app.startSession("5 min", song: "Song 120")
        XCTAssertTrue(app.staticTexts["100%"].waitForExistence(timeout: 10), "the song loaded")
        app.buttons["Set Full Speed, Guitar Off"].click()
        XCTAssertTrue(app.buttons["Set Full Speed, Guitar Off"].waitForNonExistence(timeout: 5))
        app.buttons["Clean"].click()
        app.finishSession()

        // Act
        app.sheets.radioButtons["About Right"].click()

        // Assert: keeping it is what's left, not the cold run just played
        let next = "Next time, play it at full speed now and then so it stays."
        XCTAssertTrue(
            app.sheets.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", next, next)
            ).firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testASessionEndedAwayFromItsSongStillOffersToMarkIt() throws {
        // Arrange: Song 120 played alone once already, today's cold run
        // played alone at full speed, then Today shown
        let app = FixtureLibrary(
            songs: ["Song 120"], heldAtFullSpeed: ("Song 120", 120), playedAloneYesterday: true
        ).launch()
        app.startSession("5 min", song: "Song 120")
        XCTAssertTrue(app.staticTexts["100%"].waitForExistence(timeout: 10), "the song loaded")
        app.buttons["Set Full Speed, Guitar Off"].click()
        XCTAssertTrue(app.buttons["Set Full Speed, Guitar Off"].waitForNonExistence(timeout: 5))
        app.buttons["Clean"].click()
        app.outlines["Songs"].staticTexts["Today"].click()

        // Act: stopped there
        app.groups["PlayerBar"].buttons["Stop Session"].click()
        let stop = app.sheets.buttons["Stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 5))
        stop.click()

        // Assert: the song is still the summary's to mark
        XCTAssertTrue(app.sheets.buttons["Mark as Able to Play"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testTheRatingSuggestsTheTempoForNextTime() throws {
        // Arrange: Song 120 at full speed, the cold run and three clean, not
        // passed
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession("5 min", song: "Song 120")
        XCTAssertTrue(app.buttons["Clean"].waitForExistence(timeout: 10))
        app.buttons["Clean"].click()
        for _ in 0..<3 { app.typeKey(.return, modifierFlags: []) }
        app.finishSession()

        // Act
        app.sheets.radioButtons["Too Hard"].click()

        // Assert: a tenth slower, as a share of the song's full speed
        XCTAssertTrue(
            app.sheets.staticTexts["Next time, start at 108 BPM."].waitForExistence(timeout: 5))
    }
}
