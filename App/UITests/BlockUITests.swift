import XCTest

/// The journal's 12-week block: what each week's figures say, read as
/// VoiceOver hears them.
final class BlockUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testTheBlockReadsTheSongPracticedMostAndItsTempoForFiveInARow() throws {
        // Arrange: a session on Song 120 at full speed: the cold run, then
        // five clean in a row
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession("5 min", song: "Song 120")
        XCTAssertTrue(app.buttons["Clean"].waitForExistence(timeout: 10))
        app.buttons["Clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        app.finishSession()
        app.sheets.buttons["Done"].click()

        // Act
        app.outlines["Songs"].staticTexts["Journal"].click()

        // Assert: this week names its song and best tempo, and no scale
        let week = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Week 1, this week:'")
        ).firstMatch
        XCTAssertTrue(week.waitForExistence(timeout: 10))
        let said = week.value as? String ?? ""
        XCTAssertTrue(
            said.hasSuffix("song Song 120, new this week: 5 clean in a row at 120 BPM, full speed"),
            said)
        XCTAssertFalse(said.contains("scale"), said)
    }

    @MainActor
    func testAWeekOfOnlyALoopedSectionReadsTheSectionNotTheSong() throws {
        // Arrange: five clean in a row of Song Parts 120 with its chorus
        // looped, in a step on the whole song
        let app = FixtureLibrary(songs: ["Song Parts 120"]).launch()
        app.startSession("5 min", song: "Song Parts 120")
        XCTAssertTrue(app.buttons["Clean"].waitForExistence(timeout: 10))
        app.loopSection("Chorus")
        app.buttons["Clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        app.finishSession()
        app.sheets.buttons["Done"].click()

        // Act
        app.outlines["Songs"].staticTexts["Journal"].click()

        // Assert: the week's section work shows, but a clean chorus is
        // not a clean song
        let week = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Week 1, this week:'")
        ).firstMatch
        XCTAssertTrue(week.waitForExistence(timeout: 10))
        let said = week.value as? String ?? ""
        XCTAssertTrue(said.contains("1 short day"), said)
        XCTAssertTrue(
            said.hasSuffix(
                "song Song Parts 120, new this week: Chorus alone 5 clean in a row at 120 BPM, full speed, the whole song not yet"
            ), said)
    }

    @MainActor
    func testTheBlockNamesTheSongItsFiguresAreAboutAndWhenItReachedFullSpeed() throws {
        // Arrange: five clean in a row on Song 120 at full speed
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession("5 min", song: "Song 120")
        XCTAssertTrue(app.buttons["Clean"].waitForExistence(timeout: 10))
        app.buttons["Clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        app.finishSession()
        app.sheets.buttons["Done"].click()

        // Act
        app.outlines["Songs"].staticTexts["Journal"].click()

        // Assert: named under the weeks, a figure alone can't say which,
        // after the row's name
        let named = "Song, Song 120: week 1, full speed in week 1"
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", named, named)
            )
            .firstMatch.waitForExistence(timeout: 10))
    }

    @MainActor
    func testTheBlockReadsTheScaleWorkedOnAndItsGatePartsPassed() throws {
        // Arrange: a session of the path's first scale alone
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: nil, drills: ["Scale"])
        app.finishSession()
        app.sheets.buttons["Done"].click()

        // Act
        app.outlines["Songs"].staticTexts["Journal"].click()

        // Assert: this week names the scale and how much of its gate passed
        let week = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Week 1, this week:'")
        ).firstMatch
        XCTAssertTrue(week.waitForExistence(timeout: 10))
        let said = week.value as? String ?? ""
        XCTAssertTrue(
            said.hasSuffix("scale A minor pentatonic in box 1: 0 of 3 parts of its test passed"),
            said)
    }
}
