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
    /// start marked by mistake has a way out on screen.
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
        // The loop ends where ] landed, a few seconds in: three passes end
        // it by itself.
        XCTAssertTrue(
            app.buttons["Play"].appears(within: 30), "playback stops after three passes")
        try app.auditAccessibility()
    }

    /// Play after the loop stopped by itself plays it again, as Play at a
    /// song's end plays the song again, with Start Loop a Bar Early off.
    ///
    /// The only check that Play after a loop's passes starts from the
    /// loop (`PlayerModel.startPlaying(_:from:)`, `.loopStart`);
    /// SongPlaybackTests.playStartsAgainOnceTheSongStoppedByItself pins
    /// the rule.
    @MainActor
    func testPlayAfterALoopStoppedPlaysItAgain() throws {
        // Arrange: a loop of a few seconds, stopped after three times
        let app = launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.buttons["Play"].click()
        XCTAssertTrue(Self.clockMoved(in: app), "the clock moves while playing")
        app.typeKey("]", modifierFlags: [])
        XCTAssertTrue(app.radioButtons["3 Times"].appears(within: 5))
        app.radioButtons["3 Times"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 30))
        let firstTime = app.staticTexts.matching(
            NSPredicate(format: "label == '1st time' OR value == '1st time'")
        ).firstMatch
        XCTAssertFalse(firstTime.exists, "stopped past the first time")

        // Act
        app.buttons["Play"].click()

        // Assert: through the loop from its first time again
        XCTAssertTrue(firstTime.appears(within: 5))
    }

    @MainActor
    func testALoopIsntSavedOverSectionsThatCouldntBeRead() throws {
        // Arrange: a song whose sections couldn't be read, its opening
        // looped
        let app = FixtureLibrary(songs: ["Song Parts"], lockedFile: "Song Parts/sections.json")
            .launch()
        app.outlines["Songs"].staticTexts["Song Parts"].click()
        let banner = app.descendants(matching: .any)["Library problem"]
        XCTAssertTrue(banner.appears(within: 10))
        app.buttons["Play"].click()
        XCTAssertTrue(Self.songMoved(in: app))
        app.typeKey("]", modifierFlags: [])

        // Act: save it as a section
        app.typeKey("s", modifierFlags: [.command, .option])
        XCTAssertTrue(app.sheets.staticTexts["Save Loop as Section"].appears(within: 5))
        app.sheets.textFields.firstMatch.click()
        app.typeText("Intro")
        app.sheets.buttons["Save"].click()

        // Assert: refused, as it would erase them, said, and not shown as
        // if it were kept
        let refused = "Your change to Song Parts's sections wasn't saved"
        XCTAssertTrue(
            banner.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", refused, refused)
            ).firstMatch.appears(within: 5))
        XCTAssertFalse(
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Intro, '")).firstMatch
                .exists)
    }

    /// Sections suggested as a song opens that couldn't be saved aren't
    /// asked about at Quit: the person changed nothing, and the next
    /// opening suggests them again.
    @MainActor
    func testSuggestedSectionsThatCouldntBeSavedArentAskedAboutAtQuit() throws {
        // Arrange: a song a minute long, with parts to suggest, whose
        // folder can't be written to, so the suggestions' save failed
        let app = FixtureLibrary(songs: ["Long Song"], readOnlySong: "Long Song").launch()
        app.outlines["Songs"].staticTexts["Long Song"].click()
        let suggested = app.buttons.matching(.words(containing: ", suggested, ")).firstMatch
        XCTAssertTrue(suggested.appears(within: 20), "suggested")
        let banner = app.descendants(matching: .any)["Library problem"]
        let notSaved = banner.staticTexts.matching(.text(beginning: "Couldn't save Long Song's "))
        XCTAssertTrue(notSaved.firstMatch.appears(within: 10), "not saved")

        // Act
        app.typeKey("q", modifierFlags: .command)

        // Assert: quit, unasked
        let quit = app.wait(for: .notRunning, timeout: 10)
        XCTAssertFalse(!quit && app.dialogs.firstMatch.exists, "asked about the sections")
        XCTAssertTrue(quit, "quit")
    }

    /// Sections suggested as a song opens aren't saved over the person's
    /// whose save waits for Try Again, which their save would stand in
    /// for.
    @MainActor
    func testSectionsWaitingToBeSavedArentSuggestedOver() throws {
        // Arrange: a song a minute long, with parts to suggest, whose
        // folder can't be written to; the person says one is right, and
        // that save waits
        let app = FixtureLibrary(songs: ["Long Song"], readOnlySong: "Long Song").launch()
        let sidebar = app.outlines["Songs"]
        sidebar.staticTexts["Long Song"].click()
        let suggested = app.buttons.matching(.words(containing: ", suggested, ")).firstMatch
        XCTAssertTrue(suggested.appears(within: 20), "suggested")
        suggested.rightClick()
        app.menuItems["Looks Right"].click()
        let banner = app.descendants(matching: .any)["Library problem"]
        let waits = banner.staticTexts.matching(.words(containing: "keeps what wasn't saved"))
        XCTAssertTrue(waits.firstMatch.appears(within: 5), "the person's sections wait")

        // Act: leave the song for Today, then come back until it is heard,
        // its beats found once any suggestions would show
        sidebar.staticTexts["Today"].click()
        XCTAssertTrue(suggested.disappears(within: 10), "the song closes")
        sidebar.staticTexts["Long Song"].click()
        XCTAssertTrue(app.checkBoxes["Click along with the band"].appears(within: 30), "heard")

        // Assert: not suggested again
        XCTAssertFalse(suggested.exists)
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
        app.typeKey("s", modifierFlags: [.command, .option])
        XCTAssertTrue(app.sheets.staticTexts["Save Loop as Section"].appears(within: 5))
        app.sheets.textFields.firstMatch.click()
        app.typeText("Bridge")
        app.sheets.buttons["Save"].click()

        // Assert: named as typed, the guitar still on
        let bridge = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Bridge, '"))
            .firstMatch
        XCTAssertTrue(bridge.appears(within: 5), "the g and the r typed")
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
        XCTAssertTrue(app.sheets.firstMatch.disappears(within: 5))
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

    @MainActor
    func testALoopCanStartABarEarly() throws {
        // Arrange: a 64-second song at 40 BPM (a bar is six seconds),
        // looping from 0:08 or 0:09, paused in the loop, with Start Loop a
        // Bar Early on. Each mark waits for a two-second window, which a
        // slow runner's queries can't step over.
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
        XCTAssertTrue(clock(["0:12", "0:13"]).appears(within: 10))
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
        XCTAssertTrue(label.appears(within: 5))
        let start = try XCTUnwrap(Self.loopTimes(of: label).first)
        let beforeTheLoop = clock((0..<Int(start)).map { String(format: "0:%02d", $0) })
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
    /// What the line under the waveform says with no loop: how to set one.
    @MainActor
    private static func loopHint(in app: XCUIApplication) -> XCUIElement {
        let words = "To loop a part, drag across it, or press [ and ] as it plays."
        return app.staticTexts.matching(
            NSPredicate(format: "label == %@ OR value == %@", words, words)
        ).firstMatch
    }

    /// Whether the song has left its start, read from the position
    /// slider's value in seconds, which stays past the start once a
    /// four-second song has played to its end: a slow runner can look after
    /// the whole song, past the moment ``clockMoved(in:)`` reads. `]` there
    /// loops the whole song. Not `normalizedSliderPosition`: the waveform's
    /// slider has no orientation, and CI read it as 0 at the song's end.
    @MainActor
    private static func songMoved(in app: XCUIApplication) -> Bool {
        app.sliders["Song position"].satisfies(within: 10) { ($0.value as? Double ?? 0) > 0 }
    }

    /// Whether the play clock shows a time past the start: waiting for one
    /// exact second can miss it between accessibility snapshots.
    @MainActor
    private static func clockMoved(in app: XCUIApplication) -> Bool {
        app.staticTexts.matching(
            NSPredicate(format: "label MATCHES '0:0[1-3]' OR value MATCHES '0:0[1-3]'")
        )
        .firstMatch.appears(within: 5)
    }

    /// The end of the loop a "Loop 0:00.0–0:01.2" label shows, in seconds.
    @MainActor
    private static func loopEnd(of label: XCUIElement) -> Double {
        loopTimes(of: label).last ?? -1
    }

    /// The start and end a "Loop 0:00.0–0:01.2" label shows, in seconds.
    @MainActor
    private static func loopTimes(of label: XCUIElement) -> [Double] {
        let text = (label.value as? String).flatMap { $0.isEmpty ? nil : $0 } ?? label.label
        return text.dropFirst("Loop ".count).split(separator: "–").compactMap { time in
            let parts = time.split(separator: ":")
            guard parts.count == 2, let minutes = Double(parts[0]), let seconds = Double(parts[1])
            else { return nil }
            return minutes * 60 + seconds
        }
    }
}
