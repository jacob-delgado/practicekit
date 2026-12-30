import XCTest

/// The coach's help does what it says when the person takes it (#50).
final class CoachUITests: UITestCase {
    /// The only check of a suggestion taken reading Trying It: that it is
    /// taken once, and only while offered, is pinned by
    /// `SessionRunTests.aSuggestionIsTakenOnceAndOnlyWhenOffered`. Along
    /// the way, taking a smaller loop, offered beside it, loops around
    /// here.
    @MainActor
    func testTakingSlowDownSlowsTheSong() throws {
        // Arrange: a session on Song A's step, its cold run played at full
        // speed, then help asked for
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: "Song A")
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
        app.buttons["Clean"].click()
        XCTAssertTrue(
            app.staticTexts["100%"].appears(within: 10), "the song at full speed")
        // Song A's tempo, estimated from its beats at 120 once they are
        // found: a tenth of it. Help offered before then would slow down
        // by a share of its full speed (`SlowDownShareTests`).
        let tempoFound = "(?s)Step .*\\b120,? BPM.*"
        XCTAssertTrue(
            app.groups["PlayerBar"].descendants(matching: .any).matching(
                NSPredicate(
                    format: "label MATCHES %@ OR value MATCHES %@", tempoFound, tempoFound)
            ).firstMatch.appears(within: 30), "the song's tempo found")
        app.buttons["I'm Stuck"].click()
        let slowDown = app.buttons["Try: Slow down 12 BPM."]
        XCTAssertTrue(slowDown.appears(within: 5))

        // Act: Slow Down
        slowDown.click()

        // Assert: slower than it was, and the suggestion is being tried
        XCTAssertTrue(app.staticTexts["Trying It"].appears(within: 5))
        XCTAssertFalse(app.staticTexts["100%"].exists)

        // Act: the smaller loop, still offered, with no loop yet
        let smaller = app.buttons["Try: Make the loop smaller: two bars around the change."]
        XCTAssertTrue(smaller.appears(within: 5))
        XCTAssertFalse(app.buttons["Clear Loop"].exists, "no loop before the smaller one")
        smaller.click()

        // Assert: a loop now, which can be cleared
        XCTAssertTrue(app.buttons["Clear Loop"].appears(within: 5))
    }

    @MainActor
    func testTheRunButtonsKeyCapsAreNoElementsOfTheirOwn() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()

        // Act: a session on Song A's step
        app.startSession(song: "Song A")

        // Assert: the cold run's buttons, their keys said in the buttons'
        // hints rather than read out as text beside them
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
        XCTAssertFalse(app.staticTexts["↩ Return"].exists)
        XCTAssertFalse(app.staticTexts["⌫ Delete"].exists)

        // Act: the cold run played, by its key
        app.typeKey(.return, modifierFlags: [])

        // Assert: the count's Clean and Miss, the same
        XCTAssertTrue(app.staticTexts["Next: 5 clean in a row"].appears(within: 5))
        XCTAssertFalse(app.staticTexts["↩ Return"].exists)
        XCTAssertFalse(app.staticTexts["⌫ Delete"].exists)
    }

    @MainActor
    func testAPassSaysWhatItMeansAndTheTempoForNextTime() throws {
        // Arrange: Song 120 slowed to 95% (114 BPM), its cold run played
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(
            app.staticTexts["100%"].appears(within: 10), "the song at full speed")
        app.typeKey("-", modifierFlags: [])
        XCTAssertTrue(app.staticTexts["95%"].appears(within: 5))
        app.buttons["Clean"].click()

        // Act: five clean in a row, on the first day it's played
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }

        // Assert: what passing means, the ladder, the tempo to play next, and
        // what to do with the rest of the step
        XCTAssertTrue(app.staticTexts["Passed: 5 clean in a row."].appears(within: 5))
        XCTAssertTrue(
            app.staticTexts[
                "That wasn't luck: 5 in a row at 114\u{A0}BPM. Pass 114 on another day and it goes up."
            ].exists)
        XCTAssertTrue(app.staticTexts["Next time: 114\u{A0}BPM again."].exists)
        XCTAssertTrue(
            app.staticTexts[
                "Try a few at 120 (misses are fine), loop the hardest bars, then end with one clean at 114."
            ].exists)
    }

    /// The only check that a correction of the song's tempo during a
    /// session works the step's ladder out again from the runs it moved
    /// (`SessionModel.tempoMoved()`); the runs moving are pinned by
    /// `TempoCorrectorTests.halvingTheTempoSavesItAndHalvesTheRuns`, and
    /// the ladder from them by `TempoLadderTests`.
    @MainActor
    func testATempoCorrectedAfterAPassMovesNextTimesTempo() throws {
        // Arrange: Song 120 passed at 95% (114 BPM)
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(
            app.staticTexts["100%"].appears(within: 10), "the song at full speed")
        app.typeKey("-", modifierFlags: [])
        XCTAssertTrue(app.staticTexts["95%"].appears(within: 5))
        app.buttons["Clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        XCTAssertTrue(
            app.staticTexts["Next time: 114\u{A0}BPM again."].appears(within: 5))
        app.typeKey("b", modifierFlags: [.command, .option])
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.appears(within: 10))

        // Act: the song's tempo halved, to 60
        sheet.chooseTempo(Song120Tempo.half)
        sheet.buttons["Use 60 BPM"].click()

        // Assert: the pass and next time at the tempo kept, stepping up to
        // the song's new full speed
        XCTAssertTrue(
            app.staticTexts["Next time: 57\u{A0}BPM again."].appears(within: 5))
        XCTAssertTrue(
            app.staticTexts[
                "That wasn't luck: 5 in a row at 57\u{A0}BPM. Pass 57 on another day and it goes up."
            ]
            .exists)
        XCTAssertTrue(
            app.staticTexts[
                "Try a few at 60 (misses are fine), loop the hardest bars, then end with one clean at 57."
            ].exists)
    }

    /// The only check that the window tells the session which songs can
    /// play as the library changes (`FollowsWhatCanPlay`) on every screen,
    /// not only the session's own: the tracks go while the Play screen,
    /// the rig, shows no player to turn Clean off, and a pedal's Clean
    /// there marks no run. That a song whose tracks went takes no runs is
    /// pinned by `SongsPlayableTests.aSongWhoseTracksWentCantPlay`.
    @MainActor
    func testASongThatCanNoLongerPlayTakesNoRunsAndOffersItsImport() throws {
        // Arrange: a session on Song A's step, then over to the Play screen
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: "Song A")
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
        app.goToPlay()

        // Act: Song A's separated tracks deleted in Settings, Clean there
        // as a MIDI pedal sends it, then back to the session
        app.deleteTracksInSettings(of: "Song A")
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Pedal: Clean"].click()
        app.outlines["Songs"].staticTexts["Today"].click()

        // Assert: a way forward; no word of how the cold run went, so the
        // pedal marked no run; and no run of a song that can't play
        XCTAssertTrue(app.buttons["Import Again…"].appears(within: 10))
        let said = NSPredicate(
            format: "label BEGINSWITH %@ OR value BEGINSWITH %@", "Cold run: ", "Cold run: ")
        XCTAssertTrue(
            app.staticTexts.matching(said).firstMatch.staysAway(for: 1),
            "the pedal on the Play screen marked no run")
        XCTAssertFalse(app.buttons["Clean"].isEnabled)
        XCTAssertFalse(app.buttons["I'm Stuck"].isEnabled)
    }

    @MainActor
    func testASongWhoseTracksAreGoneCanBePlayedWithTheClick() throws {
        // Arrange: Song 120's tracks deleted during its step
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
        app.deleteTracksInSettings(of: "Song 120")
        XCTAssertTrue(app.buttons["Play It with the Click"].appears(within: 10))

        // Act
        app.buttons["Play It with the Click"].click()

        // Assert: what to do, runs count again, and the tracks can still
        // come back
        let said =
            "Play Song 120 to the click, starting at 120 BPM. Change the tempo in the bar below "
            + "if you need to, and mark each run as you would with the song. Runs to the click "
            + "alone count for today, not toward playing the song with its tracks."
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label == %@ OR value == %@", said, said))
                .firstMatch.appears(within: 5))
        XCTAssertTrue(app.buttons["Clean"].isEnabled)
        XCTAssertTrue(app.buttons["Import Again…"].exists)

        // Act: the cold run, to the click
        app.buttons["Clean"].click()

        // Assert: said as played to the click, not with the guitar off
        let coldRun = app.staticTexts.matching(
            NSPredicate(
                format:
                    "(label BEGINSWITH 'Cold run: clean' AND label ENDSWITH ', to the click alone')"
                    + " OR (value BEGINSWITH 'Cold run: clean' AND value ENDSWITH ', to the click alone')"
            ))
        XCTAssertTrue(coldRun.firstMatch.appears(within: 5))
        XCTAssertFalse(
            app.staticTexts.matching(
                NSPredicate(
                    format: "label CONTAINS 'guitar off' OR value CONTAINS 'guitar off'")
            ).firstMatch.exists)
    }

    /// A step passed before its song stopped playing still says so, and
    /// where that leaves the tempo, as what was played stays; what it asks
    /// for the rest of the step, more runs, goes while Clean takes none.
    @MainActor
    func testAPassMadeBeforeTheSongCantPlayStaysSaid() throws {
        // Arrange: Song 120's cold run, then five clean at 95% (114 BPM),
        // which pass the step
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "the song at full speed")
        app.typeKey("-", modifierFlags: [])
        XCTAssertTrue(app.staticTexts["95%"].appears(within: 5), "the song at 95%")
        app.buttons["Clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        let passed = app.staticTexts["Passed: 5 clean in a row."]
        let nextTime = app.staticTexts["Next time: 114\u{A0}BPM again."]
        let restOfStep = app.staticTexts.matching(NSPredicate.text(beginning: "Try a few at "))
            .firstMatch
        XCTAssertTrue(passed.appears(within: 5), "the step passed")
        XCTAssertTrue(nextTime.exists, "next time's tempo")
        XCTAssertTrue(restOfStep.exists, "the rest of the step asked for")

        // Act: the song's separated tracks deleted
        app.deleteTracksInSettings(of: "Song 120")

        // Assert: the pass and next time's tempo still said, no more runs
        // asked for
        XCTAssertTrue(app.buttons["Play It with the Click"].appears(within: 10), "can't play")
        XCTAssertTrue(passed.exists, "the pass kept while the song can't play")
        XCTAssertTrue(nextTime.exists, "next time's tempo kept while the song can't play")
        XCTAssertFalse(restOfStep.exists, "no runs asked for while the song can't play")
    }

    @MainActor
    func testASongWhoseTracksCantBeReadTakesNoRuns() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song Unreadable"]).launch()

        // Act: a session on its step
        app.startSession(song: "Song Unreadable")

        // Assert: it says so, takes no cold run by button, and asks for
        // none
        XCTAssertTrue(app.staticTexts["Can't Play “Song Unreadable”"].appears(within: 10))
        XCTAssertFalse(app.buttons["Clean"].isEnabled)
        let asked = NSPredicate(
            format: "label BEGINSWITH %@ OR value BEGINSWITH %@", "Cold run first:",
            "Cold run first:")
        XCTAssertFalse(app.staticTexts.matching(asked).firstMatch.exists, "a cold run asked for")

        // Act: Clean by key, as a page-turner pedal sends it, and as a
        // MIDI pedal sends it
        app.typeKey(.return, modifierFlags: [])
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Pedal: Clean"].click()

        // Assert: nothing was recorded, which would say how the cold run
        // went as the key or the pedal is handled, or a hop after, so it
        // is watched for a second
        let said = NSPredicate(
            format: "label BEGINSWITH %@ OR value BEGINSWITH %@", "Cold run: ", "Cold run: ")
        XCTAssertTrue(
            app.staticTexts.matching(said).firstMatch.staysAway(for: 1),
            "no cold run recorded by Return or the pedal")
    }

    /// The coach and Session Saved say a cold run was played with the
    /// song's guitar off, and the journal keeps it so: Progress, which reads
    /// it back, says it too. What makes a run one with the guitar off is
    /// `MixSettings.leavesOut(only:)` (`MixSettingsTests`), read by
    /// `PlayerModel.guitarIsLeftOutAlone`, and what it counts for is
    /// `PlayingAlone` (`PlayingAloneTests`, `FullSpeedStageTests`); this is
    /// the only check that the player reads it and the session saves how
    /// the run was played.
    @MainActor
    func testAColdRunWithTheGuitarMutedSaysSo() throws {
        // Arrange: Song 120's cold run due, its guitar part muted
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        let today = Date.now.formatted(.dateTime.month().day())
        app.startSession(song: "Song 120")
        XCTAssertTrue(
            app.staticTexts["100%"].appears(within: 10), "the song at full speed")
        app.buttons["Show Mixer"].click()
        let mute = app.switches["Mute Guitar & Other"]
        XCTAssertTrue(mute.appears(within: 5))
        mute.click()

        // Act: the cold run, clean
        app.buttons["Clean"].click()

        // Assert: the coach says how it was played
        let said = "Cold run: clean at full speed (about 120 BPM), with the song's guitar off"
        XCTAssertTrue(app.staticTexts[said].appears(within: 5), said)

        // Act: five clean in a row, then stop
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        app.stopSession()

        // Assert: Session Saved says it too
        XCTAssertTrue(
            app.sheets.staticTexts[
                "Clean at full speed (about 120 BPM), with the song's guitar off"
            ]
            .exists)

        // Act: point at today on Progress's chart of the song, once the
        // sidebar the mixer had put away is back as the session closes
        app.sheets.buttons["Done"].click()
        XCTAssertTrue(
            app.outlines["Songs"].satisfies(within: 5) { $0.isHittable }, "the sidebar back")
        app.outlines["Songs"].staticTexts["Progress"].click()
        let title = "Fastest 5 clean runs in a row: Song 120"
        XCTAssertTrue(app.staticTexts[title].appears(within: 10))
        let chart = app.descendants(matching: .any)["Chart: \(title)"]
        chart.hover()

        // Assert: the journal kept the run as played with the guitar off
        let note =
            "Pointed at \(today): 5 clean runs in a row at 120 BPM; cold run clean at 120 BPM, with the song's guitar off"
        XCTAssertTrue(chart.descendants(matching: .any)[note].appears(within: 5), note)
    }
}
