import XCTest

/// The song's cold run, kept apart from its own chord changes: a step of
/// its own before them, the song's reps after (docs/design.md, *The
/// method*).
final class ColdRunUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launchToday() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    func testTheSongsOwnChangesComeBetweenItsColdRunAndItsReps() throws {
        // Arrange: Song A and its chord changes, a quarter of an hour
        let app = launchToday()
        app.chooseSong("Song A")
        app.chooseDrill("Chord changes")
        app.descendants(matching: .any)["15 min"].firstMatch.click()
        XCTAssertTrue(app.staticTexts["Your 15-minute plan"].waitForExistence(timeout: 5))

        // Act
        app.buttons["Edit Plan…"].click()

        // Assert: the cold run, before the drill warms the song up, then the
        // changes, then the song; each a step of its own
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.staticTexts["Edit Plan"].waitForExistence(timeout: 5))
        let tops = ["Cold run", "Chord changes", "Song"].map { sheet.staticTexts[$0].frame.minY }
        XCTAssertEqual(tops, tops.sorted())
        XCTAssertEqual(Set(tops).count, tops.count, "each in a row of its own")
    }

    @MainActor
    func testTheColdRunComesBeforeTheSongsChangesAndItsRepsAfter() throws {
        // Arrange: a quarter of an hour on Song A and its chord changes, on
        // to the cold run after tuning and hearing it
        let app = launchToday()
        app.startSession("15 min", drills: ["Chord changes"])
        for _ in 0..<2 { app.typeKey(.rightArrow, modifierFlags: .command) }
        let coldRunStep = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Step 3 of 7: Cold run'"))
        XCTAssertTrue(coldRunStep.firstMatch.waitForExistence(timeout: 5))

        // Act: the cold run
        app.buttons["Clean"].click()

        // Assert: that one run, and nothing more to play in the step
        XCTAssertTrue(
            app.staticTexts["That's today's cold run. Go on with Next Step (⌘→)."]
                .waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Clean"].exists)
        XCTAssertFalse(app.buttons["I'm Stuck"].exists)
        try app.auditAccessibility()

        // Act: on to the changes, then to the song
        app.typeKey(.rightArrow, modifierFlags: .command)
        let changes = app.buttons["Add Chords…"].waitForExistence(timeout: 5)
        app.typeKey(.rightArrow, modifierFlags: .command)

        // Assert: the song's reps open warm, the cold run played
        XCTAssertTrue(changes)
        XCTAssertTrue(
            app.staticTexts[
                "First run: play it once, straight through. It counts toward 5 clean in a row."
            ]
            .waitForExistence(timeout: 5))
    }

    @MainActor
    func testAColdRunNotCleanIsSaidToBeNormal() throws {
        // Arrange: a session on Song A, its cold run asked for
        let app = launchToday()
        app.startSession()
        XCTAssertTrue(app.buttons["Miss"].waitForExistence(timeout: 10))

        // Act
        app.buttons["Miss"].click()

        // Assert: what a missed cold run is for, under how it went
        let normal = "That's normal for a cold run: it shows what to work on today."
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", normal, normal)
            ).firstMatch.waitForExistence(timeout: 5))
    }
}
