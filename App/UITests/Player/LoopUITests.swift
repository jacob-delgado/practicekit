import XCTest

/// The A-B loop: passes and stopping after some, saving it as a section,
/// nudging its edges by key, and starting a bar early.
final class LoopUITests: UITestCase {
    /// A library of the 64-second Song Long, which plays on through a
    /// test's steps: on a slow runner a click on Pause landed 2.4 seconds
    /// after the clock was read, once the four-second Song A had ended, and
    /// played it again (seen on CI).
    @MainActor
    private func launch() -> XCUIApplication {
        FixtureLibrary(songs: ["Song Long"]).launch()
    }

    /// With no loop, the player says how to set one. [ marks where the
    /// loop starts, which the line under the waveform says; ] there makes
    /// no loop, and says why and what to do, rather than nothing; and the
    /// start marked by mistake has a way out: Cancel on screen, or \
    /// (Clear Loop).
    ///
    /// The only check of the line's sentences (`LoopRow`) and its
    /// Cancel (`PlayerModel.setLoop(nil)`); LoopMarkerTests pins where
    /// a loop may start and end.
    @MainActor
    func testMarkingALoopIsSaidAndCancelClearsTheStart() throws {
        // Arrange: how to loop said, with no loop
        let app = launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        let hint = Self.loopHint(in: app)
        let shown = hint.appears(within: 5)

        // Act: paused a moment in, the start marked there
        app.buttons["Play"].click()
        XCTAssertTrue(Self.clockMoved(in: app), "the clock moves while playing")
        app.buttons["Pause"].click()
        app.typeKey("[", modifierFlags: [])

        // Assert: how to loop was said; now where the loop starts
        XCTAssertTrue(shown, "how to loop is said with no loop")
        let marked = app.staticTexts.matching(
            NSPredicate(
                format: "label BEGINSWITH 'Loop starts at ' OR value BEGINSWITH 'Loop starts at '")
        ).firstMatch
        XCTAssertTrue(marked.appears(within: 5))
        XCTAssertTrue(hint.disappears(within: 5), "the start marked is said instead")

        // Act: \, Clear Loop, then the start marked again
        app.typeKey("\\", modifierFlags: [])
        let cleared = hint.appears(within: 5)
        app.typeKey("[", modifierFlags: [])

        // Assert: \ cleared the start; marked again, it is said again
        XCTAssertTrue(cleared, "\\ clears a start marked with no loop yet")
        XCTAssertTrue(marked.appears(within: 5))

        // Act: the end where it starts
        app.typeKey("]", modifierFlags: [])

        // Assert: refused, saying why
        let said = "The end has to come after "
        let refused = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", said, said)
        ).firstMatch
        XCTAssertTrue(refused.appears(within: 5))
        XCTAssertFalse(app.buttons["Clear Loop"].exists, "no loop was made")

        // Act: Cancel
        let cancel = app.buttons["Cancel"]
        XCTAssertTrue(cancel.appears(within: 5))
        cancel.click()

        // Assert: how to set a loop, again
        XCTAssertTrue(hint.appears(within: 5))
    }

    /// A section's actions are on the player for the section playing, not
    /// only in its Control-click menu; Rename… takes a name with a g, the
    /// Playback menu's No Guitar key, typed whole.
    @MainActor
    func testClickingASectionShowsItsActionsWhichLoopAndRenameIt() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song Parts 120"]).launch()
        app.outlines["Songs"].staticTexts["Song Parts 120"].click()
        let chorus = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chorus, '"))
            .firstMatch
        XCTAssertTrue(chorus.appears(within: 10))

        // Act: to the chorus, then its own Loop
        chorus.click()
        let loop = app.buttons["Loop"]
        XCTAssertTrue(loop.appears(within: 5))
        loop.click()

        // Assert
        XCTAssertTrue(app.buttons["Clear Loop"].appears(within: 5))
        XCTAssertTrue(app.buttons["Rename…"].exists)
        try app.auditAccessibility()

        // Act: renamed
        app.buttons["Rename…"].click()
        let name = app.sheets.textFields.firstMatch
        XCTAssertTrue(name.appears(within: 5), "Rename open")
        name.click()
        app.typeKey("a", modifierFlags: .command)
        app.typeText("Big Chorus")
        app.sheets.buttons["Save"].click()

        // Assert: named as typed
        XCTAssertTrue(
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Big Chorus, '"))
                .firstMatch.appears(within: 5), "the g typed")
    }

    /// A loop's pass is shown in place of how to loop, and the loop stops
    /// by itself after the passes chosen; the player passes the audit.
    @MainActor
    func testALoopShowsItsPassAndCanStopAfterSome() throws {
        // Arrange
        let app = launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))

        // Act: play a moment from the start, then end a loop there
        app.buttons["Play"].click()
        XCTAssertTrue(
            Self.clockMoved(in: app), "the clock moves while playing")
        app.typeKey("]", modifierFlags: [])
        XCTAssertTrue(
            app.radioButtons["3 Times"].appears(within: 5),
            "the stop-after choices appear")
        app.radioButtons["3 Times"].click()

        // Assert: the time through it, and how to loop said no more
        let time = "[0-9]+[a-z]{2} time"
        let timeThrough = app.staticTexts.matching(
            NSPredicate(format: "label MATCHES %@ OR value MATCHES %@", time, time))
        XCTAssertTrue(timeThrough.firstMatch.exists, "the time through it is shown")
        XCTAssertFalse(Self.loopHint(in: app).exists, "how to loop is said no more")
        // The loop ends where ] landed, seconds in: three passes end it by
        // itself.
        XCTAssertTrue(
            app.buttons["Play"].appears(within: Self.threePasses(in: app)),
            "playback stops after three passes")
        try app.auditAccessibility()
    }

    /// Play after the loop stopped by itself plays it again, as Play at a
    /// song's end plays the song again, with Start Loop a Bar Early off.
    ///
    /// The first time again is watched at a quarter speed, a loop of four
    /// seconds or more lasting sixteen: while a song plays, a slow runner
    /// waits after a click for the app to settle, until the song stopped
    /// on CI (6.7 s after Play, 2026-12-23), past all three times through
    /// a loop of two seconds.
    ///
    /// The only check that Play after a loop's passes starts from the
    /// loop (`PlayerModel.startPlaying(_:from:)`, `.loopStart`);
    /// SongPlaybackTests.playStartsAgainOnceTheSongStoppedByItself pins
    /// the rule.
    @MainActor
    func testPlayAfterALoopStoppedPlaysItAgain() throws {
        // Arrange: a loop of four seconds or more, stopped after three
        // times, then slowed to a quarter
        let app = launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.buttons["Play"].click()
        XCTAssertTrue(Self.clock(at: 4...59, in: app).appears(within: 15), "the clock past 0:04")
        app.typeKey("]", modifierFlags: [])
        XCTAssertTrue(app.radioButtons["3 Times"].appears(within: 5))
        app.radioButtons["3 Times"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: Self.threePasses(in: app)))
        let firstTime = app.staticTexts.matching(
            NSPredicate(format: "label == '1st time' OR value == '1st time'")
        ).firstMatch
        XCTAssertFalse(firstTime.exists, "stopped past the first time")
        // Slower, 5% a press, from 100% to 25%, the slowest.
        for _ in 0..<15 { app.typeKey("-", modifierFlags: []) }
        XCTAssertTrue(app.staticTexts["25%"].appears(within: 5), "slowed to a quarter")

        // Act
        app.buttons["Play"].click()

        // Assert: through the loop from its first time again
        XCTAssertTrue(firstTime.appears(within: 5))
    }

    /// Its name typed whole: G (No Guitar) and R (Record), the Playback
    /// menu's plain keys, go to the field while it has the keyboard.
    @MainActor
    func testALoopSavedAsASectionAppearsAboveTheWaveform() throws {
        // Arrange: loop the opening second
        let app = launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.buttons["Play"].click()
        XCTAssertTrue(Self.clockMoved(in: app))
        app.typeKey("]", modifierFlags: [])

        // Act: save it as a section
        Self.saveLoop(as: "Bridge", in: app)

        // Assert: named as typed, the guitar still on
        XCTAssertTrue(
            Self.band(named: "Bridge", in: app).appears(within: 5), "the g and the r typed")
        XCTAssertFalse(
            app.staticTexts.matching(
                NSPredicate(
                    format: "label BEGINSWITH 'The guitar part is off' "
                        + "OR value BEGINSWITH 'The guitar part is off'")
            ).firstMatch.exists, "G typed, not No Guitar")
        // Pause first: while the loop plays the clock and playhead change
        // every frame, and the audit can time out waiting for them to settle.
        // A click, not Space: a key pressed as the sheet closes can reach
        // the window before it takes keys again and be lost (seen on CI,
        // even after the sheet had gone). PlayerUITests proves Space.
        app.buttons["Pause"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 5))
        try app.auditAccessibility()
    }

    @MainActor
    func testALoopsEndMovesABeatAtATimeByKey() throws {
        // Arrange: Song Long 120 (a beat is half a second), a loop ended a
        // moment in, then paused. Long, as a slow Mac's moment can reach
        // the end of a short song, past which the end can't move.
        let app = FixtureLibrary(songs: ["Song Long 120"]).launch()
        app.outlines["Songs"].staticTexts["Song Long 120"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.buttons["Play"].click()
        XCTAssertTrue(Self.clockMoved(in: app), "the clock moves while playing")
        app.typeKey("]", modifierFlags: [])
        app.typeKey(" ", modifierFlags: [])
        let label = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Loop ' OR value BEGINSWITH 'Loop '")
        ).firstMatch
        XCTAssertTrue(label.appears(within: 5))
        let before = Self.loopEnd(of: label)

        // Act: Option-Shift-Right, the end a beat later
        app.typeKey(.rightArrow, modifierFlags: [.option, .shift])

        // Assert
        XCTAssertTrue(
            eventually(within: 5, for: "the loop's end half a second later") {
                abs(Self.loopEnd(of: label) - before - 0.5) < 0.05
            })
    }

    /// A take recorded in the loop's first pass ends where the loop
    /// changes, and is kept: by its end moved a beat, by [ inside it, and
    /// by a loop dragged across the waveform. The only check that the
    /// player ends it (`PlayerModel`'s `applyLoop` calling
    /// `SongPlayback.loopChanged`), whose rule
    /// `SongPlaybackTests.aTakeEndsWhereTheLoopChangesInAnyPass` pins.
    /// A dragged loop, like the coach's smaller loop (`PlayerModel.loop`
    /// of a part), also goes to the new loop's start, a move that ends a
    /// take on its own; only the first two tell the loop's change apart.
    @MainActor
    func testChangingTheLoopEndsATakeInItsFirstPass() throws {
        // Arrange: Song Long 120 looped from a moment in to about 0:12,
        // paused at the loop's start, ten seconds before it wraps
        let app = FixtureLibrary(songs: ["Song Long 120"]).launch()
        app.outlines["Songs"].staticTexts["Song Long 120"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.buttons["Play"].click()
        XCTAssertTrue(Self.clockMoved(in: app), "the clock moves while playing")
        app.typeKey("[", modifierFlags: [])
        let twelve = ["0:12", "0:13"]
        let end = app.staticTexts.matching(
            NSPredicate(format: "label IN %@ OR value IN %@", twelve, twelve)
        ).firstMatch
        XCTAssertTrue(end.appears(within: 20), "the song at 0:12")
        app.typeKey("]", modifierFlags: [])
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(app.buttons["Play"].appears(within: 5), "paused in the loop")
        let stopRecording = app.buttons["Stop Recording"]
        let take = { (number: Int) in
            app.checkBoxes.matching(NSPredicate(format: "label BEGINSWITH 'Take \(number), from '"))
                .firstMatch
        }
        // The song, played on in the loop past a take, paused and back at
        // the loop's start: its first pass.
        let backToTheLoopsStart = {
            app.typeKey(" ", modifierFlags: [])
            XCTAssertTrue(app.buttons["Play"].appears(within: 5), "paused")
            app.buttons["Back to Loop Start"].click()
        }

        // Act: recording in the loop's first pass, its end moved a beat
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(stopRecording.appears(within: 5), "recording")
        // Recording a moment, so the take holds sound to keep.
        sleep(2)
        app.typeKey(.rightArrow, modifierFlags: [.option, .shift])

        // Assert: the take ended there, before the loop wraps, and kept
        XCTAssertTrue(stopRecording.disappears(within: 3), "the take ends as the end moves")
        XCTAssertTrue(take(1).appears(within: 10), "the first take kept")

        // Act: paused and back at the loop's start, so the next take is
        // in its first pass too, not one the loop wrapped into; then
        // recording again, the loop's start marked inside it
        backToTheLoopsStart()
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(stopRecording.appears(within: 5), "recording again")
        // Recording a moment, so the take holds sound to keep.
        sleep(2)
        app.typeKey("[", modifierFlags: [])

        // Assert
        XCTAssertTrue(stopRecording.disappears(within: 3), "the take ends as the start moves")
        XCTAssertTrue(take(2).appears(within: 10), "the second take kept")

        // Act: in the first pass again, a new loop dragged across the
        // waveform from about 0:13 to 0:26
        backToTheLoopsStart()
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(stopRecording.appears(within: 5), "recording a third time")
        // Recording a moment, so the take holds sound to keep.
        sleep(2)
        // The waveform, a slider to VoiceOver.
        let waveform = app.sliders["Song position"]
        waveform.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).click(
            forDuration: 0.1,
            thenDragTo: waveform.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.5)))

        // Assert
        XCTAssertTrue(stopRecording.disappears(within: 3), "the take ends as a loop is dragged")
        XCTAssertTrue(take(3).appears(within: 10), "the third take kept")
    }

    @MainActor
    func testALoopCanStartABarEarly() throws {
        // Arrange: a 64-second song at 40 BPM (a bar is six seconds),
        // looping from where [ lands, 0:08 or later, to two seconds or
        // more after, paused in the loop, slowed to a quarter speed, with
        // Start Loop a Bar Early on. As the song plays, a slow runner
        // types a key up to ten seconds late, as XCTest waits for the app
        // to settle (seen on CI): ] waits for the clock past where [
        // landed, not for a moment of it.
        let app = FixtureLibrary(songs: ["Song Long 40"]).launch()
        app.outlines["Songs"].staticTexts["Song Long 40"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.buttons["Play"].click()
        let clock = { (times: [String]) in
            app.staticTexts.matching(
                NSPredicate(format: "label IN %@ OR value IN %@", times, times)
            ).firstMatch
        }
        XCTAssertTrue(clock(["0:08", "0:09"]).appears(within: 20))
        app.typeKey("[", modifierFlags: [])
        let marked = app.staticTexts.matching(
            NSPredicate(
                format: "label BEGINSWITH 'Loop starts at ' OR value BEGINSWITH 'Loop starts at '")
        ).firstMatch
        XCTAssertTrue(marked.appears(within: 5))
        let markedAt = try XCTUnwrap(Self.loopTimes(of: marked).first)
        guard Int(markedAt) + 2 <= 63 else {
            return XCTFail("[ landed at \(markedAt) s, too late for ] two seconds after it")
        }
        XCTAssertTrue(clock(Self.clockReadings(Int(markedAt) + 2...63)).appears(within: 15))
        app.typeKey("]", modifierFlags: [])
        app.typeKey(" ", modifierFlags: [])
        // Slower, 5% a press, from 100% to 25%, the slowest.
        for _ in 0..<15 { app.typeKey("-", modifierFlags: []) }
        XCTAssertTrue(app.staticTexts["25%"].appears(within: 5))
        app.menuBars.menuBarItems["Playback"].click()
        app.menuItems["Start Loop a Bar Early"].click()
        // Without the lead-in the clock never reads earlier than the loop's
        // start; with it, at a quarter speed, it reads earlier for 24
        // seconds, longer than a slow runner takes from Play to Pause (8 s
        // seen on CI, past a lead-in played at full speed).
        let label = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Loop ' OR value BEGINSWITH 'Loop '")
        ).firstMatch
        XCTAssertTrue(label.appears(within: 5))
        let start = try XCTUnwrap(Self.loopTimes(of: label).first)
        let beforeTheLoop = clock(Self.clockReadings(0..<Int(start)))
        XCTAssertFalse(beforeTheLoop.exists)

        // Act: play, and pause at once, so the clock stays in the lead-in
        // (it shows there for only a bar)
        app.typeKey(" ", modifierFlags: [])
        app.typeKey(" ", modifierFlags: [])

        // Assert: playback began a bar before the loop
        XCTAssertTrue(beforeTheLoop.appears(within: 3))
    }
}

extension LoopUITests {
    /// Saves the loop as a section named `name`, typed whole, by the
    /// Playback menu's key, and waits for its sheet to close.
    @MainActor
    static func saveLoop(as name: String, in app: XCUIApplication) {
        app.typeKey("s", modifierFlags: [.command, .option])
        XCTAssertTrue(app.sheets.staticTexts["Save Loop as Section"].appears(within: 5))
        app.sheets.textFields.firstMatch.click()
        app.typeText(name)
        app.sheets.buttons["Save"].click()
        XCTAssertTrue(app.sheets.firstMatch.disappears(within: 5))
    }

    /// The section strip's band for the section named `name`: VoiceOver
    /// reads its name first ("Bridge, 0:00 to 0:01").
    @MainActor
    static func band(named name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(name), ")).firstMatch
    }

    /// What the line under the waveform says with no loop: how to set one.
    @MainActor
    private static func loopHint(in app: XCUIApplication) -> XCUIElement {
        let words = "To loop a part, drag across it, or press [ and ] as it plays."
        return app.staticTexts.matching(
            NSPredicate(format: "label == %@ OR value == %@", words, words)
        ).firstMatch
    }

    /// Whether the play clock shows a time past the start, any second of
    /// the song's first minute: the query may come seconds after Play, as
    /// a runner slow to settle after the click waits for the app (4.9 s
    /// seen on CI, the clock past 0:03), and waiting for a few exact
    /// seconds can miss them. The 64-second songs' length, 1:04, never
    /// matches.
    @MainActor
    static func clockMoved(in app: XCUIApplication) -> Bool {
        let past = "0:(0[1-9]|[1-5][0-9])"
        return app.staticTexts.matching(
            NSPredicate(format: "label MATCHES %@ OR value MATCHES %@", past, past)
        )
        .firstMatch.appears(within: 5)
    }

    /// How long three passes through the loop take, from its label, with
    /// ten seconds to spare: it ends where ] landed, which is later when
    /// the clock was read late.
    @MainActor
    private static func threePasses(in app: XCUIApplication) -> TimeInterval {
        let label = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Loop ' OR value BEGINSWITH 'Loop '")
        ).firstMatch
        guard label.appears(within: 5) else { return 30 }
        let times = loopTimes(of: label)
        guard let start = times.first, let end = times.last else { return 30 }
        return 3 * (end - start) + 10
    }

    /// The end of the loop a "Loop 0:00.0–0:01.2" label shows, in seconds.
    @MainActor
    private static func loopEnd(of label: XCUIElement) -> Double {
        loopTimes(of: label).last ?? -1
    }

    /// The times a loop's line shows, in seconds: the start and end of
    /// "Loop 0:00.0–0:01.2", or the start of "Loop starts at 0:10.0.
    /// Press ] where it ends."
    @MainActor
    static func loopTimes(of label: XCUIElement) -> [Double] {
        let text = (label.value as? String).flatMap { $0.isEmpty ? nil : $0 } ?? label.label
        return text.matches(of: /(\d+):(\d+(?:\.\d+)?)/).compactMap { time in
            guard let minutes = Double(time.output.1), let seconds = Double(time.output.2)
            else { return nil }
            return minutes * 60 + seconds
        }
    }

    /// The play clock reading any second in `seconds` of the song.
    @MainActor
    static func clock(
        at seconds: ClosedRange<Int>, in app: XCUIApplication
    )
        -> XCUIElement
    {
        let readings = clockReadings(seconds)
        return app.staticTexts.matching(
            NSPredicate(format: "label IN %@ OR value IN %@", readings, readings)
        ).firstMatch
    }

    /// What the play clock reads over `seconds` of the song: "0:08",
    /// "1:02".
    private static func clockReadings(_ seconds: some Sequence<Int>) -> [String] {
        seconds.map { String(format: "%d:%02d", $0 / 60, $0 % 60) }
    }
}
