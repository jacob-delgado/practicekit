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

    /// With no loop, the player says how to set one, which goes once one
    /// is set.
    @MainActor
    func testWithNoLoopThePlayerSaysHowToLoop() throws {
        // Arrange
        let app = launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        let words = "To loop a part, drag across it, or press [ and ] as it plays."
        let hint = app.staticTexts.matching(
            NSPredicate(format: "label == %@ OR value == %@", words, words)
        ).firstMatch
        let shown = hint.waitForExistence(timeout: 5)

        // Act: end a loop a moment in
        app.buttons["Play"].click()
        XCTAssertTrue(Self.clockMoved(in: app), "the clock moves while playing")
        app.typeKey("]", modifierFlags: [])

        // Assert
        XCTAssertTrue(shown)
        XCTAssertTrue(hint.waitForNonExistence(timeout: 5))
    }

    /// [ marks where the loop starts, which the line under the waveform
    /// says until ] ends the loop.
    @MainActor
    func testMarkingALoopsStartSaysWhereItStarts() throws {
        // Arrange
        let app = launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.buttons["Play"].click()
        XCTAssertTrue(Self.clockMoved(in: app), "the clock moves while playing")

        // Act
        app.typeKey("[", modifierFlags: [])

        // Assert
        let marked = app.staticTexts.matching(
            NSPredicate(
                format: "label BEGINSWITH 'Loop starts at ' OR value BEGINSWITH 'Loop starts at '")
        ).firstMatch
        XCTAssertTrue(marked.waitForExistence(timeout: 5))
    }

    /// ] where [ marked the start makes no loop, and says why and what to
    /// do, rather than nothing.
    @MainActor
    func testAnEndAtTheStartSaysItHasToComeAfter() throws {
        // Arrange: paused a moment in, the start marked there
        let app = launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.buttons["Play"].click()
        XCTAssertTrue(Self.clockMoved(in: app), "the clock moves while playing")
        app.buttons["Pause"].click()
        app.typeKey("[", modifierFlags: [])

        // Act
        app.typeKey("]", modifierFlags: [])

        // Assert
        let said = "The end has to come after "
        let refused = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", said, said)
        ).firstMatch
        XCTAssertTrue(refused.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Clear Loop"].exists, "no loop was made")
    }

    /// A start [ marked by mistake has a way out on screen.
    @MainActor
    func testCancelClearsAMarkedStart() throws {
        // Arrange: a start marked a moment in
        let app = launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.buttons["Play"].click()
        XCTAssertTrue(Self.clockMoved(in: app), "the clock moves while playing")
        app.typeKey("[", modifierFlags: [])
        let cancel = app.buttons["Cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))

        // Act
        cancel.click()

        // Assert: how to set a loop, again
        let words = "To loop a part, drag across it, or press [ and ] as it plays."
        let hint = app.staticTexts.matching(
            NSPredicate(format: "label == %@ OR value == %@", words, words)
        ).firstMatch
        XCTAssertTrue(hint.waitForExistence(timeout: 5))
    }

    /// A section's actions are on the player for the section playing, not
    /// only in its Control-click menu.
    @MainActor
    func testClickingASectionShowsItsActionsAndLoopsIt() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song Parts 120"]).launch()
        app.outlines["Songs"].staticTexts["Song Parts 120"].click()
        let chorus = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chorus, '"))
            .firstMatch
        XCTAssertTrue(chorus.waitForExistence(timeout: 10))

        // Act: to the chorus, then its own Loop
        chorus.click()
        let loop = app.buttons["Loop"]
        XCTAssertTrue(loop.waitForExistence(timeout: 5))
        loop.click()

        // Assert
        XCTAssertTrue(app.buttons["Clear Loop"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Rename…"].exists)
        try app.auditAccessibility()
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
            app.radioButtons["3 Times"].waitForExistence(timeout: 5),
            "the stop-after choices appear")
        app.radioButtons["3 Times"].click()

        // Assert
        let time = "[0-9]+[a-z]{2} time"
        let timeThrough = app.staticTexts.matching(
            NSPredicate(format: "label MATCHES %@ OR value MATCHES %@", time, time))
        XCTAssertTrue(timeThrough.firstMatch.exists, "the time through it is shown")
        // The loop is about a second long: three passes end it by itself.
        XCTAssertTrue(
            app.buttons["Play"].waitForExistence(timeout: 10), "playback stops after three passes")
        try app.auditAccessibility()
    }

    /// Play after the loop stopped by itself plays it again, as Play at a
    /// song's end plays the song again, with Start Loop a Bar Early off.
    @MainActor
    func testPlayAfterALoopStoppedPlaysItAgain() throws {
        // Arrange: a loop of about a second, stopped after three times
        let app = launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.buttons["Play"].click()
        XCTAssertTrue(Self.clockMoved(in: app), "the clock moves while playing")
        app.typeKey("]", modifierFlags: [])
        XCTAssertTrue(app.radioButtons["3 Times"].waitForExistence(timeout: 5))
        app.radioButtons["3 Times"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        let firstTime = app.staticTexts.matching(
            NSPredicate(format: "label == '1st time' OR value == '1st time'")
        ).firstMatch
        XCTAssertFalse(firstTime.exists, "stopped past the first time")

        // Act
        app.buttons["Play"].click()

        // Assert: through the loop from its first time again
        XCTAssertTrue(firstTime.waitForExistence(timeout: 5))
    }

    @MainActor
    func testALoopIsntSavedOverSectionsThatCouldntBeRead() throws {
        // Arrange: a song whose sections couldn't be read, its opening
        // looped
        let app = FixtureLibrary(songs: ["Song Parts"], lockedFile: "Song Parts/sections.json")
            .launch()
        app.outlines["Songs"].staticTexts["Song Parts"].click()
        let banner = app.descendants(matching: .any)["Library problem"]
        XCTAssertTrue(banner.waitForExistence(timeout: 10))
        app.buttons["Play"].click()
        XCTAssertTrue(Self.songMoved(in: app))
        app.typeKey("]", modifierFlags: [])

        // Act: save it as a section
        app.typeKey("s", modifierFlags: [.command, .option])
        XCTAssertTrue(app.sheets.staticTexts["Save Loop as Section"].waitForExistence(timeout: 5))
        app.sheets.textFields.firstMatch.click()
        app.typeText("Intro")
        app.sheets.buttons["Save"].click()

        // Assert: refused, as it would erase them, said, and not shown as
        // if it were kept
        let refused = "Your change to Song Parts's sections wasn't saved"
        XCTAssertTrue(
            banner.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", refused, refused)
            ).firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Intro, '")).firstMatch
                .exists)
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
        // A click, not Space: a key pressed as the sheet closes can reach
        // the window before it takes keys again and be lost (seen on CI,
        // even after the sheet had gone). PlayerUITests proves Space.
        XCTAssertTrue(app.sheets.firstMatch.waitForNonExistence(timeout: 5))
        app.buttons["Pause"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 5))
        try app.auditAccessibility()
    }

    /// Whether the song has left its start, read from the position
    /// slider's value in seconds, which stays past the start once a
    /// four-second song has played to its end: a slow runner can look after
    /// the whole song, past the moment ``clockMoved(in:)`` reads. `]` there
    /// loops the whole song. Not `normalizedSliderPosition`: the waveform's
    /// slider has no orientation, and CI read it as 0 at the song's end.
    @MainActor
    private static func songMoved(in app: XCUIApplication) -> Bool {
        let moved = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value > 0"),
            object: app.sliders["Song position"])
        return XCTWaiter().wait(for: [moved], timeout: 10) == .completed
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
        // Arrange: Song Long 120 (a beat is half a second), a loop ended a
        // moment in, then paused. Long, as a slow Mac's moment can reach
        // the end of a short song, past which the end can't move.
        let app = FixtureLibrary(songs: ["Song Long 120"]).launch()
        app.outlines["Songs"].staticTexts["Song Long 120"].click()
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
        loopTimes(of: label).last ?? -1
    }

    /// The start and end a "Loop 0:00.0–0:01.2" label shows, in seconds.
    private static func loopTimes(of label: XCUIElement) -> [Double] {
        let text = (label.value as? String).flatMap { $0.isEmpty ? nil : $0 } ?? label.label
        return text.dropFirst("Loop ".count).split(separator: "–").compactMap { time in
            let parts = time.split(separator: ":")
            guard parts.count == 2, let minutes = Double(parts[0]), let seconds = Double(parts[1])
            else { return nil }
            return minutes * 60 + seconds
        }
    }

    @MainActor
    func testALoopCanStartABarEarly() throws {
        // Arrange: a 64-second song at 40 BPM (a bar is six seconds),
        // looping from 0:08 or 0:09, paused in the loop, with Start Loop a
        // Bar Early on. Each mark waits for a two-second window, which a
        // slow runner's queries can't step over.
        let app = FixtureLibrary(songs: ["Song Long 40"]).launch()
        app.outlines["Songs"].staticTexts["Song Long 40"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.buttons["Play"].click()
        let clock = { (times: [String]) in
            app.staticTexts.matching(
                NSPredicate(format: "label IN %@ OR value IN %@", times, times)
            ).firstMatch
        }
        XCTAssertTrue(clock(["0:08", "0:09"]).waitForExistence(timeout: 20))
        app.typeKey("[", modifierFlags: [])
        XCTAssertTrue(clock(["0:12", "0:13"]).waitForExistence(timeout: 10))
        app.typeKey("]", modifierFlags: [])
        app.typeKey(" ", modifierFlags: [])
        app.menuBars.menuBarItems["Playback"].click()
        app.menuItems["Start Loop a Bar Early"].click()
        // Without the lead-in the clock never reads earlier than the loop's
        // start; with it, it reads earlier for at least five seconds, longer
        // than a slow runner takes between two keys (2.7 s seen on CI).
        let label = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Loop ' OR value BEGINSWITH 'Loop '")
        ).firstMatch
        XCTAssertTrue(label.waitForExistence(timeout: 5))
        let start = try XCTUnwrap(Self.loopTimes(of: label).first)
        let beforeTheLoop = clock((0..<Int(start)).map { String(format: "0:%02d", $0) })
        XCTAssertFalse(beforeTheLoop.exists)

        // Act: play, and pause at once, so the clock stays in the lead-in
        // (it shows there for only a bar)
        app.typeKey(" ", modifierFlags: [])
        app.typeKey(" ", modifierFlags: [])

        // Assert: playback began a bar before the loop
        XCTAssertTrue(beforeTheLoop.waitForExistence(timeout: 3))
    }
}
