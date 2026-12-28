import XCTest

/// Choosing how to play a song's chords, at a session's chord changes
/// step.
final class ChordChooserUITests: UITestCase {
    @MainActor
    func testACapoSaysWhichShapesArePlayedAndHowTheySound() throws {
        // Arrange: G and C at a 15-minute session's chord changes step
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession("15 min", drills: ["Chord changes"])
        // Tune, hear it first and the cold run, then the changes, before
        // the song
        for _ in 0..<3 { app.typeKey(.rightArrow, modifierFlags: .command) }
        XCTAssertTrue(app.buttons["Add Chords…"].appears(within: 5))
        app.buttons["Add Chords…"].click()
        app.popovers.textFields.firstMatch.click()
        app.typeText("G C\r")
        XCTAssertTrue(app.staticTexts["Chords: G C"].appears(within: 5))

        // Act
        app.radioButtons["Fret 3"].click()

        // Assert: the shapes held, and the chords they sound as
        let line = "With a capo at fret 3, you play E and A shapes; they sound as G and C."
        XCTAssertTrue(app.staticTexts[line].appears(within: 5))
    }

    @MainActor
    func testAChordItDoesntKnowIsSaidWhereItWasTyped() throws {
        // Arrange: a 15-minute session's chord changes step, its chords
        // being typed
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession("15 min", drills: ["Chord changes"])
        for _ in 0..<3 { app.typeKey(.rightArrow, modifierFlags: .command) }
        XCTAssertTrue(app.buttons["Add Chords…"].appears(within: 5))
        app.buttons["Add Chords…"].click()
        app.popovers.textFields.firstMatch.click()

        // Act
        app.typeText("G H\r")

        // Assert: said in the popover, still open for the fix
        let problem = app.popovers.staticTexts.matching(
            NSPredicate(
                format: "label BEGINSWITH %@ OR value BEGINSWITH %@", "PracticeKit doesn't know H",
                "PracticeKit doesn't know H"))
        XCTAssertTrue(problem.firstMatch.appears(within: 5))
    }

    /// The shapes a person chooses for a song's chords are theirs: kept
    /// for them as they choose, and shown to them at the song's next
    /// session, never to someone else, who sees the song's chords in their
    /// own shapes. `ChordShapeChoiceTests` pins the journal's rule.
    ///
    /// The only check of the chord step's glue into the journal's shapes
    /// (`ChordStepModel.choose(_:for:)`, `saveShapes`, `readShapes`).
    @MainActor
    func testTheShapesChosenForASongsChordsAreTheirsAlone() throws {
        // Arrange: Alex adds G and C to Song A in a session, and chooses
        // G's second shape
        let app = FixtureLibrary(songs: ["Song A"], people: ["Sam", "Alex"]).launch()
        let menu = personMenu(in: app)
        waitUntil(menu, reads: "Who's practicing: Alex")
        app.startSession("15 min", drills: ["Chord changes"])
        toTheChordStep(in: app)
        XCTAssertTrue(app.buttons["Add Chords…"].appears(within: 5), "no chords yet")
        app.buttons["Add Chords…"].click()
        app.popovers.textFields.firstMatch.click()
        app.typeText("G C\r")
        XCTAssertTrue(app.staticTexts["Chords: G C"].appears(within: 5), "G and C added")
        let secondG = ways(toPlay: "G", in: app).element(boundBy: 1)
        let step = app.scrollViews.containing(.any, identifier: "Ways to play G").firstMatch
        ColdRunUITests.scroll(step, toShow: secondG)
        secondG.click()
        XCTAssertTrue(secondG.satisfies(within: 5) { $0.isSelected }, "Alex's shape chosen")
        app.stopSession()
        app.sheets.buttons["Done"].click()

        // Act: Sam chosen, at the song's chord changes in a session
        choose("Sam", in: menu, of: app)
        app.startSession("15 min", drills: ["Chord changes"])
        toTheChordStep(in: app)

        // Assert: the song's chords, in Sam's own shapes, the first of G's
        XCTAssertTrue(app.staticTexts["Chords: G C"].appears(within: 5), "the song's chords")
        XCTAssertTrue(ways(toPlay: "G", in: app).element(boundBy: 0).isSelected, "Sam's own")
        XCTAssertFalse(secondG.isSelected, "not Alex's")

        // Act: Alex chosen again, at the song's chord changes
        app.stopSession()
        app.sheets.buttons["Done"].click()
        choose("Alex", in: menu, of: app)
        app.startSession("15 min", drills: ["Chord changes"])
        toTheChordStep(in: app)

        // Assert: G in the shape Alex chose
        XCTAssertTrue(secondG.satisfies(within: 5) { $0.isSelected }, "Alex's shape kept")
    }

    /// The ways to play `chord` offered in the step's shapes: a group
    /// whose type macOS 27.3 gives as Other, so found by its label alone.
    @MainActor
    private func ways(toPlay chord: String, in app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any)["Ways to play \(chord)"].buttons
    }

    /// Chooses `name` from the person `menu`, once the session's summary
    /// has closed, and waits for them to practice.
    @MainActor
    private func choose(_ name: String, in menu: XCUIElement, of app: XCUIApplication) {
        menu.click()
        app.popovers.buttons[name].click()
        waitUntil(menu, reads: "Who's practicing: \(name)")
    }

    /// Steps on, one step at a time, to the session's chord changes: past
    /// Tune, Hear It First and the cold run, which only the song's first
    /// session of the day has.
    @MainActor
    private func toTheChordStep(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        let shapes = app.radioButtons["1. Choose Shapes"]
        let step = app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH 'Step '"))
            .firstMatch
        for _ in 0..<5 where !shapes.exists {
            let before = step.value as? String
            app.typeKey(.rightArrow, modifierFlags: .command)
            XCTAssertTrue(
                step.satisfies(within: 5) { $0.value as? String != before }, "stepped on",
                file: file, line: line)
        }
        XCTAssertTrue(shapes.appears(within: 5), "at the chord changes", file: file, line: line)
    }
}
