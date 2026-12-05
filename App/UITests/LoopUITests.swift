import XCTest

/// The A-B loop: passes and stopping after some, saving it as a section,
/// nudging its edges by key, and starting a bar early.
final class LoopUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch() -> XCUIApplication {
        FixtureLibrary(songs: ["Song A", "Song B"], songsWithoutStems: ["Song C"]).launch()
    }

    @MainActor
    func testALoopShowsItsPassAndCanStopAfterSome() throws {
        // Arrange
        let app = launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))

        // Act: play a moment from the start, then end a loop there
        app.buttons["Play"].click()
        XCTAssertTrue(
            Self.clockMoved(in: app), "the clock moves while playing")
        app.typeKey("]", modifierFlags: [])
        XCTAssertTrue(
            app.radioButtons["3 passes"].waitForExistence(timeout: 5),
            "the stop-after choices appear")
        app.radioButtons["3 passes"].click()

        // Assert
        let pass = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Pass ' OR value BEGINSWITH 'Pass '"))
        XCTAssertTrue(pass.firstMatch.exists, "the pass is shown")
        // The loop is about a second long: three passes end it by itself.
        XCTAssertTrue(
            app.buttons["Play"].waitForExistence(timeout: 10), "playback stops after three passes")
        try app.auditAccessibility()
    }

    @MainActor
    func testALoopSavedAsASectionAppearsAboveTheWaveform() throws {
        // Arrange: loop the opening second
        let app = launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.buttons["Play"].click()
        XCTAssertTrue(Self.clockMoved(in: app))
        app.typeKey("]", modifierFlags: [])

        // Act: save it as a section
        app.typeKey("s", modifierFlags: [.command, .option])
        XCTAssertTrue(app.sheets.staticTexts["Save Loop as Section"].waitForExistence(timeout: 5))
        app.sheets.textFields.firstMatch.click()
        app.typeText("Chorus")
        app.sheets.buttons["Save"].click()

        // Assert
        let chorus = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chorus, '"))
            .firstMatch
        XCTAssertTrue(chorus.waitForExistence(timeout: 5))
        // Pause first: while the loop plays the clock and playhead change
        // every frame, and the audit can time out waiting for them to settle.
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 5))
        try app.auditAccessibility()
    }

    /// Whether the play clock shows a time past the start: waiting for one
    /// exact second can miss it between accessibility snapshots.
    @MainActor
    private static func clockMoved(in app: XCUIApplication) -> Bool {
        app.staticTexts.matching(
            NSPredicate(format: "label MATCHES '0:0[1-3]' OR value MATCHES '0:0[1-3]'")
        )
        .firstMatch.waitForExistence(timeout: 5)
    }

    @MainActor
    func testALoopsEndMovesABeatAtATimeByKey() throws {
        // Arrange: Song 120 (a beat is half a second), a loop ended a moment
        // in, then paused
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.outlines["Songs"].staticTexts["Song 120"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.buttons["Play"].click()
        XCTAssertTrue(Self.clockMoved(in: app), "the clock moves while playing")
        app.typeKey("]", modifierFlags: [])
        app.typeKey(" ", modifierFlags: [])
        let label = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Loop ' OR value BEGINSWITH 'Loop '")
        ).firstMatch
        XCTAssertTrue(label.waitForExistence(timeout: 5))
        let before = Self.loopEnd(of: label)

        // Act: Option-Shift-Right, the end a beat later
        app.typeKey(.rightArrow, modifierFlags: [.option, .shift])

        // Assert
        let moved = expectation(
            for: NSPredicate { _, _ in abs(Self.loopEnd(of: label) - before - 0.5) < 0.05 },
            evaluatedWith: label)
        wait(for: [moved], timeout: 5)
    }

    /// The end of the loop a "Loop 0:00.0–0:01.2" label shows, in seconds.
    private static func loopEnd(of label: XCUIElement) -> Double {
        let text = (label.value as? String).flatMap { $0.isEmpty ? nil : $0 } ?? label.label
        guard let end = text.split(separator: "–").last else { return -1 }
        let parts = end.split(separator: ":")
        guard parts.count == 2, let minutes = Double(parts[0]), let seconds = Double(parts[1])
        else { return -1 }
        return minutes * 60 + seconds
    }

    @MainActor
    func testALoopCanStartABarEarly() throws {
        // Arrange: Song 120 (a bar is two seconds), looping from about 0:02,
        // paused in the loop, with Start Loop a Bar Early on
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.outlines["Songs"].staticTexts["Song 120"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.buttons["Play"].click()
        let clock = { (text: String) in
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", text, text)
            ).firstMatch
        }
        XCTAssertTrue(clock("0:02").waitForExistence(timeout: 10))
        app.typeKey("[", modifierFlags: [])
        XCTAssertTrue(clock("0:03").waitForExistence(timeout: 5))
        app.typeKey("]", modifierFlags: [])
        app.typeKey(" ", modifierFlags: [])
        app.menuBars.menuBarItems["Playback"].click()
        app.menuItems["Start Loop a Bar Early"].click()
        // The loop starts between 0:02 and 0:03, so a bar earlier reads 0:00
        // or 0:01; without the lead-in the clock stays at 0:02 or later.
        let early = ["0:00", "0:01"]
        let beforeTheLoop = app.staticTexts.matching(
            NSPredicate(format: "label IN %@ OR value IN %@", early, early)
        ).firstMatch
        XCTAssertFalse(beforeTheLoop.exists)

        // Act: play, and pause at once, so the clock stays in the lead-in
        // (it shows there for only a bar, which a slow runner can miss)
        app.typeKey(" ", modifierFlags: [])
        app.typeKey(" ", modifierFlags: [])

        // Assert: playback began a bar before the loop
        XCTAssertTrue(beforeTheLoop.waitForExistence(timeout: 3))
    }
}
