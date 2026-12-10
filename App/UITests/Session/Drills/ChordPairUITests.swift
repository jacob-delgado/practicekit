import XCTest

/// Two chords chosen to change between, with no song needed.
final class ChordPairUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testTwoChordsWithoutASongDrillTheirChange() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))

        // Act: chord changes with no song asks for two chords; A to D
        app.chooseDrill("Chord changes")
        XCTAssertTrue(
            app.sheets.radioGroups.matching(identifier: "From").firstMatch.waitForExistence(
                timeout: 5))
        app.pick("A", in: "From")
        app.pick("D", in: "To")
        try app.auditAccessibility()
        app.sheets.buttons["Choose"].click()
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()

        // Assert: the step is that change
        XCTAssertTrue(app.staticTexts["A to D"].waitForExistence(timeout: 10))

        // Act: a minute on it (two seconds under test), one clean change
        app.radioButtons["2. Practice Changes"].click()
        // Paused, the minute can't start
        app.typeKey("p", modifierFlags: [.command, .option])
        XCTAssertFalse(app.buttons["Start the Minute"].isEnabled)
        app.typeKey("p", modifierFlags: [.command, .option])
        app.buttons["Start the Minute"].click()
        XCTAssertTrue(
            app.staticTexts["Time's up. How many clean changes?"].waitForExistence(timeout: 10))
        app.buttons["More Clean Changes"].click()
        app.buttons["Save"].click()

        // Assert
        let saved = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Saved: 1 clean change.'"))
        XCTAssertTrue(saved.firstMatch.waitForExistence(timeout: 5))
        try app.auditAccessibility()
    }

    @MainActor
    func testTheChooserOffersBSevenAndTheFirstMinorBarreChords() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))

        // Act: open the chooser
        app.chooseDrill("Chord changes")
        let from = app.sheets.radioGroups.matching(identifier: "From").firstMatch
        XCTAssertTrue(from.waitForExistence(timeout: 5))

        // Assert: offered
        for chord in ["B7", "Bm", "F♯m"] {
            XCTAssertTrue(from.radioButtons[chord].exists, chord)
        }

        // Act: Bm to F♯m, for five minutes
        app.pick("Bm", in: "From")
        app.pick("F♯m", in: "To")
        app.sheets.buttons["Choose"].click()
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()

        // Assert: each in the shape beginners learn, the barre offered too
        XCTAssertTrue(app.staticTexts["Bm to F♯m"].waitForExistence(timeout: 10))
        for (chord, charts) in [
            ("Bm", ["x-x-4-4-3-2", "x-2-4-4-3-2"]), ("F♯m", ["x-x-4-2-2-2", "2-4-4-2-2-2"]),
        ] {
            for chart in charts {
                XCTAssertTrue(way(chart, toPlay: chord, in: app).exists, "\(chord) \(chart)")
            }
        }
        try app.auditAccessibility()
    }

    @MainActor
    func testChangesChosenAgainInTheStepAreTheOnesItDrills() throws {
        // Arrange: a session on A to D
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.chooseDrill("Chord changes")
        let from = app.sheets.radioGroups.matching(identifier: "From").firstMatch
        XCTAssertTrue(from.waitForExistence(timeout: 5))
        app.pick("A", in: "From")
        app.pick("D", in: "To")
        app.sheets.buttons["Choose"].click()
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.staticTexts["A to D"].waitForExistence(timeout: 10))

        // Act: E to A, from the step
        app.buttons["Choose Changes…"].click()
        XCTAssertTrue(from.waitForExistence(timeout: 5))
        app.pick("E", in: "From")
        app.pick("A", in: "To")
        app.sheets.buttons["Choose"].click()

        // Assert: the step drills it
        XCTAssertTrue(app.staticTexts["E to A"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["A to D"].exists)

        // Act: the Session menu opens it too
        app.menuBars.menuBarItems["Session"].click()
        app.menuItems["Choose Changes…"].click()

        // Assert: on the change chosen
        XCTAssertTrue(from.waitForExistence(timeout: 5))
        XCTAssertEqual(from.radioButtons["E"].value as? Int, 1)
        app.typeKey(.escape, modifierFlags: [])
    }

    /// The way to play `chord` whose frets read `chart`, scrolled into the
    /// window: the grid builds only the ways it shows, and a window with
    /// scroll bars showing fits them one to a row.
    @MainActor
    private func way(
        _ chart: String, toPlay chord: String, in app: XCUIApplication
    )
        -> XCUIElement
    {
        let ways = "Ways to play \(chord)"
        let way = app.descendants(matching: .any)[ways].buttons
            .matching(NSPredicate(format: "label CONTAINS %@", chart)).firstMatch
        let page = app.scrollViews.containing(NSPredicate(format: "label == %@", ways)).firstMatch
        for _ in 0..<10 where !way.exists {
            page.scroll(byDeltaX: 0, deltaY: -400)
        }
        return way
    }
}
