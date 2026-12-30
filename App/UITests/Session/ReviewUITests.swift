import XCTest

/// The review: planned the minutes its song takes, then one run through a
/// song played before, rated Clean or Miss, and for a miss, whether it
/// kept going, on the same two keys.
final class ReviewUITests: UITestCase {
    @MainActor
    func testThePlayThroughIsPlannedTheMinutesItsSongTakes() throws {
        // Arrange: a song just over a minute long, and everything else
        // chosen, which leaves its play-through two minutes
        let app = FixtureLibrary(songs: ["Song Long"]).launch()
        app.chooseSong("Song Long")
        app.chooseDrill("Warm-up")
        app.chooseDrill("Scale")
        app.chooseDrill("Chord changes")

        // Act
        app.descendants(matching: .any)["15 min"].firstMatch.click()

        // Assert: its length rounded up and a minute to set up, three
        XCTAssertTrue(app.staticTexts["Your 15-minute plan"].appears(within: 5))
        let tile = NSPredicate(
            format: "label BEGINSWITH %@ OR value BEGINSWITH %@", "Play-through, 3 minutes",
            "Play-through, 3 minutes")
        XCTAssertTrue(app.staticTexts.matching(tile).firstMatch.appears(within: 5))
    }

    /// The only check of a one-part play-through on its own screen: the
    /// part named, the coach's Loop the Verse, and the miss rated without
    /// a question. Which part, and when, is pinned by
    /// `ReviewPartInTimeTests` and `ReviewPartTests`; a miss over one part
    /// slipping in it by
    /// `RunThroughTests.aMissIsAnsweredOverWhatTheRunPlayedAsItWasMarked`.
    @MainActor
    func testAReviewTooShortForItsSongPlaysOnePart() throws {
        // Act: 11 minutes of everything on a song just over a minute
        // long, a verse and a chorus marked, whose play-through has two
        // minutes and its song's reps none to spare; on to it
        let app = launchToAOnePartPlayThrough()

        // Assert: the first part, looped from the bar before
        let prompt = NSPredicate(
            format: "label BEGINSWITH %@ OR value BEGINSWITH %@",
            "This step has time for one part of Song Long Parts: the Verse",
            "This step has time for one part of Song Long Parts: the Verse")
        XCTAssertTrue(app.staticTexts.matching(prompt).firstMatch.appears(within: 5))
        XCTAssertTrue(app.buttons["Loop the Verse"].exists)

        // Act: a miss that kept going
        app.typeKey(.delete, modifierFlags: [])
        XCTAssertTrue(
            app.staticTexts["Did you keep going to the end?"].appears(within: 5))
        waitToAnswer(app.buttons["Kept Going"])
        app.typeKey(.return, modifierFlags: [])

        // Assert: not asked where, as it slipped in the one part played
        XCTAssertTrue(
            app.staticTexts["You kept going: that's the skill."].appears(within: 5))
        XCTAssertFalse(app.staticTexts["Where did it slip?"].exists)
    }

    /// A review's run through holds Key at the band's key with the rest of
    /// its set-up: said under the set-up before the run, given back as the
    /// run is marked, and said under its line until the step ends. The
    /// only check of the run through saying Key's move and return
    /// (`FullSpeedGuitarOff`, `RunThroughCoach`, `RunThroughOutcome`),
    /// whose words `KeyMoveWordsTests` pins. Along the way, its prompt
    /// and the run's line say "about" a tempo only estimated: the only
    /// check of `runThroughLine` saying it (`HowPlayed.said(_:)`, whose
    /// words `HowPlayedTests` pins).
    @MainActor
    func testAReviewsRunThroughSaysKeysMoveAndGivesItBack() throws {
        // Arrange: on the review of a learned song kept with Key up 2
        // frets, its tempo estimated
        let app = launchToTheReviewOfALearnedSong("Shifted Song 120")
        let prompt = ColdRunUITests.text(
            beginning: "Play Shifted Song 120 once with the band, its guitar off, at full speed "
                + "(about 120 BPM)", in: app)
        XCTAssertTrue(prompt.appears(within: 10), "the tempo said as estimated")

        // Act: set up as it asks
        app.buttons["Set Full Speed, Guitar Off"].click()

        // Assert: Key's move said under the set-up
        let moved =
            "Key was up 2 frets (B minor): the band plays in its own key, A minor, for this run. "
            + "Play Am shapes with no capo."
        XCTAssertTrue(ColdRunUITests.text(moved, in: app).appears(within: 10), "Key's move said")

        // Act: Miss
        app.typeKey(.delete, modifierFlags: [])

        // Assert: Key back, said under the run with its question
        XCTAssertTrue(app.staticTexts["Did you keep going to the end?"].appears(within: 5))
        XCTAssertTrue(ColdRunUITests.keyUp(frets: 2, in: app).appears(within: 5), "Key back")
        let back = ColdRunUITests.text(
            "Key is back up 2 frets (B minor), as you had it: if you took your capo off for the "
                + "run, put it back on.", in: app)
        XCTAssertTrue(back.exists, "Key's return said")

        // Act: it kept going
        waitToAnswer(app.buttons["Kept Going"])
        app.typeKey(.return, modifierFlags: [])

        // Assert: still said, under how it went, said as its prompt said
        // the tempo
        XCTAssertTrue(app.staticTexts["You kept going: that's the skill."].appears(within: 5))
        XCTAssertTrue(back.exists, "Key's return said until the step ends")
        let line = ColdRunUITests.text(
            "Once through at full speed (about 120 BPM), the song's guitar off: miss, kept going",
            in: app)
        XCTAssertTrue(line.exists, "the run's tempo said as estimated")
    }

    @MainActor
    func testAMissedRunIsAskedIfItKeptGoingOnTheSameKeys() throws {
        // Arrange
        let app = launchToTheReview()

        // Act: Miss
        app.typeKey(.delete, modifierFlags: [])

        // Assert: asked, Return and Delete answering it
        XCTAssertTrue(
            app.staticTexts["Did you keep going to the end?"].appears(within: 5))
        XCTAssertTrue(app.buttons["Kept Going"].exists && app.buttons["Stopped"].exists)
        app.menuBars.menuBarItems["Session"].click()
        XCTAssertTrue(app.menuItems["Kept Going"].exists && app.menuItems["Stopped"].exists)
        app.typeKey(.escape, modifierFlags: [])
        try app.auditAccessibility()

        // Act: Return, kept going
        waitToAnswer(app.buttons["Kept Going"])
        app.typeKey(.return, modifierFlags: [])

        // Assert: what it means, and what comes next, counted again
        XCTAssertTrue(
            app.staticTexts["You kept going: that's the skill."].appears(within: 5))
        XCTAssertTrue(app.buttons["Clean"].exists && app.buttons["Miss"].exists)
    }

    @MainActor
    func testAStoppedRunAsksWhereThenLoopsThePartThenTheSongOnceMore() throws {
        // Arrange: the play-through of a song with a verse and a chorus
        // marked, with the time to play it whole
        let app = launchToThePlayThroughOfSongLongParts()

        // Act: Miss, and it stopped
        app.typeKey(.delete, modifierFlags: [])
        waitToAnswer(app.buttons["Stopped"])
        app.typeKey(.delete, modifierFlags: [])

        // Assert: asked where, each part a button and a key
        XCTAssertTrue(app.staticTexts["Where did it slip?"].appears(within: 5))
        XCTAssertTrue(app.buttons["Verse"].exists && app.buttons["Chorus"].exists)
        app.menuBars.menuBarItems["Session"].click()
        XCTAssertTrue(app.menuItems["Verse"].exists && app.menuItems["Chorus"].exists)
        app.typeKey(.escape, modifierFlags: [])
        waitToAnswer(app.buttons["Chorus"])
        try app.auditAccessibility()

        // Act: 2, the Chorus
        app.typeKey("2", modifierFlags: [])

        // Assert: the run says where it slipped, and the loop is offered
        let line = NSPredicate(
            format: "label CONTAINS %@ OR value CONTAINS %@", "slipped in the Chorus",
            "slipped in the Chorus")
        XCTAssertTrue(app.staticTexts.matching(line).firstMatch.appears(within: 5))
        let loop = app.buttons.matching(NSPredicate.text(beginning: "Loop the Chorus")).firstMatch
        XCTAssertTrue(loop.exists)

        // Act: the loop, brought into view under the steps above it
        loop.click()

        // Assert: on
        XCTAssertTrue(app.buttons["Clear Loop"].appears(within: 5), "the loop on")

        // Act: held 3 clean in a row
        for _ in 0..<3 { app.typeKey(.return, modifierFlags: []) }

        // Assert: the song once more, set up as the run was
        let onceMore = app.staticTexts.matching(
            NSPredicate.text(beginning: "3 clean in a row on the Chorus: it holds."))
        XCTAssertTrue(onceMore.firstMatch.appears(within: 5))
        XCTAssertTrue(
            app.buttons.matching(NSPredicate.text(beginning: "Play the Whole Song")).firstMatch
                .exists, "the run's set-up offered, the loop still on")
        try app.auditAccessibility()

        // Act: clean once more
        app.typeKey(.return, modifierFlags: [])

        // Assert: the step is done
        XCTAssertTrue(
            app.staticTexts["Once more: clean. Go on with Next Step (⌘→)."]
                .appears(within: 5))
    }

    /// While the song can't play, the coach of a run through that slipped
    /// asks for no loop or run once more: Clean and Miss take none, so
    /// neither the loop's runs to hold nor its set-up shows, though how
    /// the run went stays. The only check that the slip's loop reads
    /// `SessionModel.asksForRuns`.
    @MainActor
    func testAStoppedRunsLoopIsAskedForNoMoreWhileTheSongCantPlay() throws {
        // Arrange: the play-through of Song Long Parts missed, stopped and
        // slipped in the Chorus, its loop offered
        let app = launchToThePlayThroughOfSongLongParts()
        app.typeKey(.delete, modifierFlags: [])
        waitToAnswer(app.buttons["Stopped"])
        app.typeKey(.delete, modifierFlags: [])
        waitToAnswer(app.buttons["Chorus"])
        app.typeKey("2", modifierFlags: [])
        let loop = app.buttons.matching(NSPredicate.text(beginning: "Loop the Chorus")).firstMatch
        let asked = app.staticTexts.matching(
            NSPredicate.text(beginning: "Only that first run counts.")
        ).firstMatch
        XCTAssertTrue(loop.appears(within: 5), "the loop offered")
        XCTAssertTrue(asked.exists, "the loop's runs asked for")

        // Act: the song's separated tracks deleted
        app.deleteTracksInSettings(of: "Song Long Parts")

        // Assert: no loop or runs asked for, and how the run went kept
        XCTAssertTrue(app.buttons["Import Again…"].appears(within: 10), "the song can't play")
        XCTAssertFalse(asked.exists, "no loop's runs asked for while the song can't play")
        XCTAssertFalse(loop.exists, "no loop offered while the song can't play")
        let line = NSPredicate(
            format: "label CONTAINS %@ OR value CONTAINS %@", "slipped in the Chorus",
            "slipped in the Chorus")
        XCTAssertTrue(
            app.staticTexts.matching(line).firstMatch.exists, "how the run went, kept")
    }

    /// While the song can't play, a run through's question still takes its
    /// answer, as nothing it asks is a run, so it says nothing of runs:
    /// the line on why no runs count is for Clean and Miss, dimmed.
    @MainActor
    func testARunThroughsQuestionSaysNothingOfRunsWhileTheSongCantPlay() throws {
        // Arrange: the play-through of Song Long Parts missed, asked if it
        // kept going
        let app = launchToThePlayThroughOfSongLongParts()
        app.typeKey(.delete, modifierFlags: [])
        let keptGoing = app.buttons["Kept Going"]
        waitToAnswer(keptGoing)

        // Act: the song's separated tracks deleted
        app.deleteTracksInSettings(of: "Song Long Parts")

        // Assert: no line on runs over the question, which still takes its
        // answer
        XCTAssertTrue(app.buttons["Import Again…"].appears(within: 10), "the song can't play")
        let why = app.staticTexts.matching(NSPredicate.text(beginning: "No runs count"))
        XCTAssertFalse(why.firstMatch.exists, "no line on runs over the question's answers")
        waitToAnswer(keptGoing)

        // Act: answered
        keptGoing.click()

        // Assert: the question answered
        XCTAssertTrue(app.buttons["Stopped"].disappears(within: 5), "the question answered")
    }

    /// The mixer a session keeps open from step to step shows none for a
    /// song its player can't open, and shows again on a step that can:
    /// the only check that a player whose song can't play closes only the
    /// mixer it keeps itself, never its session's (`PlayerView`).
    @MainActor
    func testTheSessionsMixerStaysOpenPastASongThatCantPlay() throws {
        // Arrange: a session on Song A, then the review of a song whose
        // separated tracks can't be read; the mixer open on Song A's step
        let reviewed = "Song B Unreadable"
        let app = FixtureLibrary(songs: ["Song A", reviewed], reviewStopped: reviewed).launch()
        app.chooseSong("Song A")
        app.descendants(matching: .any)["15 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Stop Session"].appears(within: 10))
        let songAsStep = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Step 3 of 5' OR value BEGINSWITH 'Step 3 of 5'")
        ).firstMatch
        for _ in 0..<4 where !songAsStep.appears(within: 1) {
            app.typeKey(.rightArrow, modifierFlags: .command)
        }
        XCTAssertTrue(songAsStep.exists, "on Song A's last step")
        let show = app.buttons["Show Mixer"]
        XCTAssertTrue(show.appears(within: 10))
        show.click()
        let noGuitar = app.switches["No guitar"]
        XCTAssertTrue(noGuitar.appears(within: 5), "the mixer open")

        // Act: on to the review
        app.typeKey(.rightArrow, modifierFlags: .command)

        // Assert: no mixer for a song that can't play
        XCTAssertTrue(
            app.staticTexts["Can't Play “\(reviewed)”"].appears(within: 10), "it can't play")
        XCTAssertTrue(noGuitar.disappears(within: 5), "no mixer for it")

        // Act: back to Song A's step
        app.typeKey(.leftArrow, modifierFlags: .command)

        // Assert: the session's mixer still open
        XCTAssertTrue(noGuitar.appears(within: 10), "the mixer open on Song A's step")
    }

    @MainActor
    func testALearnedSongStoppedAgainIsOfferedBackToWorkingOn() throws {
        // Arrange
        let app = launchToTheReviewOfALearnedSong()

        // Act: Miss, and it stopped again
        app.typeKey(.delete, modifierFlags: [])
        waitToAnswer(app.buttons["Stopped"])
        app.typeKey(.delete, modifierFlags: [])

        // Assert: offered back to Working On
        let fading =
            "Song B is fading: it stopped in its last 2 reviews. Move it back to Working On?"
        XCTAssertTrue(app.staticTexts[fading].appears(within: 5))
        try app.auditAccessibility()

        // Act
        app.buttons["Move to Working On"].click()

        // Assert
        XCTAssertTrue(app.staticTexts["Song B is back in Working On."].appears(within: 5))
    }

    /// The only check of what a clean play-through says, "Once through …:
    /// clean" and to go on, which SessionModel words. That it leaves
    /// nothing to count is pinned by
    /// `ReviewCoachTests.aCleanRunThroughLeavesNothingToCount` and
    /// `RunThroughTests.aCleanRunIsRatedAtOnce`. Along the way, the
    /// play-through planned is of the song practiced last, and the step
    /// shows its player.
    @MainActor
    func testACleanRunIsAllTheReviewAsks() throws {
        // Arrange: a session on Song B saved
        let app = launchAfterASessionOnSongB()

        // Act: plan 15 minutes on Song A
        planAPlayThroughOfSongB(in: app)

        // Assert: the plan plays Song B through, the review step of a song
        // not yet learned; its tile read as text
        let tile = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Play-through, ' AND value ENDSWITH ', Song B'"))
        XCTAssertTrue(tile.firstMatch.appears(within: 5))

        // Act: start, and on to the play-through
        startOnToThePlayThrough(in: app)

        // Assert: the step shows Song B's player, to play it through
        let step = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Step 4 of 5: Play-through'"))
        XCTAssertTrue(step.firstMatch.exists, "the step is Song B's play-through")
        XCTAssertTrue(app.buttons["Record"].appears(within: 10))

        // Act: Clean
        app.typeKey(.return, modifierFlags: [])

        // Assert: on to the next step, no run left to count
        let clean = NSPredicate(
            format:
                "(label BEGINSWITH 'Once through' AND label ENDSWITH ': clean') "
                + "OR (value BEGINSWITH 'Once through' AND value ENDSWITH ': clean')")
        XCTAssertTrue(app.staticTexts.matching(clean).firstMatch.appears(within: 5))
        XCTAssertTrue(app.staticTexts["Go on with Next Step (⌘→)."].exists)
        XCTAssertFalse(app.buttons["Clean"].exists)
    }
}
