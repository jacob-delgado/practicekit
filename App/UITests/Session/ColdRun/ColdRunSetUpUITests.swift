import XCTest

/// The cold run's set-up is for the run only: the person's saved mix
/// stays as it was, Key comes back after the run, and a mix that leaves
/// part of the band out says what the run needs (docs/design.md, *The
/// method*). The helpers are ``ColdRunUITests``'.
final class ColdRunSetUpUITests: UITestCase {
    /// The run's band is heard for this run only: a mix saved with the
    /// vocals muted and the bass soloed stays so through the cold run,
    /// the mixer showing the band as heard while it lasts, and the coach
    /// says what the run changed. The only check of `end(at:)` dropping
    /// the step's set-up (`dropTheTestSetUp(onStep:as:)`), whose rule
    /// `TestSetUpsTests` pins, of the mixer's strips showing
    /// `PlayerModel.shownMix`, and of a strip changed saving the control
    /// changed alone (`PlayerModel.changeStrip`), whose rules
    /// `RunMixTests` pins: Guitar & Other's Solo shows the person's own,
    /// to take off, while the run holds the guitar off.
    @MainActor
    func testTheColdRunsSetUpLeavesTheSavedMixAsItWas() throws {
        // Arrange: Song 120, held at full speed yesterday, kept with its
        // vocals muted and its bass soloed
        let app = FixtureLibrary(songs: ["Song 120"], heldAtFullSpeed: ("Song 120", 120)).launch()
        app.outlines["Songs"].staticTexts["Song 120"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10), "the song open")
        ColdRunUITests.showMixer(in: app)
        app.switches["Mute Vocals"].click()
        app.switches["Solo Bass"].click()
        app.outlines["Songs"].staticTexts["Today"].click()

        // Act: its cold run, set up as the step begins
        app.startSession(song: "Song 120")

        // Assert: what the run changed, said, and shown in the mixer
        let changed = ColdRunUITests.setUpLine + " For this run only: vocals on, nothing soloed."
        XCTAssertTrue(ColdRunUITests.text(changed, in: app).appears(within: 10), "said")
        ColdRunUITests.showMixer(in: app)
        XCTAssertEqual(app.switches["Mute Vocals"].value as? Int, 0, "the vocals heard")
        XCTAssertEqual(app.switches["Solo Bass"].value as? Int, 0, "the bass not soloed")

        // Act: the vocals' fader moved, as the mixer shows them heard
        let vocals = app.sliders["Vocals volume"]
        let mixer = app.scrollViews.containing(.slider, identifier: "Vocals volume").firstMatch
        ColdRunUITests.scroll(mixer, toShow: vocals)
        vocals.adjust(toNormalizedSliderPosition: 0.5)

        // Assert: the person's own mix back with the change, the vocals
        // still muted in it
        XCTAssertTrue(
            app.switches["Mute Vocals"].satisfies(within: 5) { $0.value as? Int == 1 },
            "the vocals muted, as saved")

        // Act: Guitar & Other soloed, its guitar still off for the run
        let guitarSolo = app.switches["Solo Guitar & Other"]
        ColdRunUITests.scroll(mixer, toShow: guitarSolo)
        guitarSolo.click()

        // Assert: the person's solo shown, and why the band still plays
        XCTAssertTrue(
            guitarSolo.satisfies(within: 5) { $0.value as? Int == 1 }, "the solo shown, saved")
        let offForTheRun = ColdRunUITests.text("The guitar is off for this run.", in: app)
        XCTAssertTrue(offForTheRun.exists, "the guitar off for the run, said")

        // Act: the solo taken off again
        guitarSolo.click()

        // Assert
        XCTAssertTrue(
            guitarSolo.satisfies(within: 5) { $0.value as? Int == 0 }, "the solo taken off")

        // Act: the session stopped before the run
        app.stopSession()

        // Assert: the saved mix as it was, in the mixer behind the summary
        XCTAssertEqual(app.switches["Mute Vocals"].value as? Int, 1, "the vocals still muted")
        XCTAssertEqual(app.switches["Solo Bass"].value as? Int, 1, "the bass still soloed")
    }

    /// Key and the capo come back after the cold run on a player opened
    /// again: the session keeps the person's own from before the run, not
    /// the step's player, which knows a capo only from its own visit, and
    /// says them with the song's key, read after the player opened. The
    /// only check of a player opened again holding the capo from the
    /// step's move (`PlayerModel.hold(_:movedBefore:changed:)`) and giving
    /// it back with Key (`PlayerModel.dropTheTestSetUp()`).
    @MainActor
    func testKeyComesBackAfterTheColdRunOnAPlayerOpenedAgain() throws {
        // Arrange: Key and the capo held for the cold run; then over to
        // Play and back, which closes the step's player and opens another
        let app = Self.holdKeyAndTheCapoForTheColdRun()
        let moved = Self.keyAndCapoMoved
        app.goToPlay()
        app.outlines["Songs"].staticTexts["Today"].click()
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10), "back on the cold run")
        XCTAssertTrue(
            ColdRunUITests.text(moved, in: app).appears(within: 10),
            "the key read, and the capo as it was before the run")

        // Act
        app.buttons["Clean"].click()

        // Assert
        XCTAssertTrue(ColdRunUITests.keyUpOneFret(in: app).appears(within: 5), "Key back up 1 fret")
        let back = "Key is back up 1 fret (B♭ minor), as you had it: put your capo back on fret 1."
        XCTAssertTrue(
            ColdRunUITests.text(back, in: app).exists, "Key's return, its key named, the capo's")
    }

    /// Key moved by the person while the step holds it and the capo for
    /// the cold run: the capo the step still holds is said beside what is
    /// off. The only check of `SongSetUp`'s line of what is off saying
    /// `KeyMove.capoHeldSaid`, whose words `KeyMoveWordsTests` pins.
    @MainActor
    func testKeyMovedInTheHoldSaysTheCapoStillHeld() throws {
        // Arrange
        let app = Self.holdKeyAndTheCapoForTheColdRun()

        // Act: Key the person's own again
        ColdRunUITests.keyControl("Raise Key", in: app).click()

        // Assert
        let held = ColdRunUITests.text(
            beginning: "Key is up 1 fret", ending: "Keep your capo off for this run.", in: app)
        XCTAssertTrue(held.appears(within: 5), "the capo still held, said beside what is off")
    }

    /// Key kept off the band's key, on a song the band played tuned down,
    /// goes to the band's key on the person's guitar, not the recording's,
    /// worked out again on every press of Set Up for the Cold Run, and
    /// neither Key's row nor Tuning and Capo offers or names a capo for the
    /// run's Key: a capo of the person's own put on as it holds stays
    /// theirs on the next press, Key at the band's key with it, its shapes
    /// named; a player opened again, which knows no capo, names the shapes
    /// to play without one; and only the person's own Key comes back, as
    /// it was. The only checks of the hold
    /// moving Key to `bandsKey` and placing it again (`PlayerModel.hold`),
    /// whose rules `SongTuningTests`, `KeyMoveForTheTestTests` and
    /// `TestSetUpsTests` pin.
    @MainActor
    func testKeyGoesToTheBandsKeyOnYourGuitarWorkedOutOnEveryPress() throws {
        // Arrange: Shifted Flat Song 120, played in E♭ standard, kept with
        // Key up 2 frets, held at full speed yesterday
        let song = "Shifted Flat Song 120"
        let app = FixtureLibrary(songs: [song], heldAtFullSpeed: (song, 120)).launch()

        // Act: its cold run, as the step begins
        app.startSession(song: song)

        // Assert: Key at the band's key on a standard guitar, and said;
        // once the key is read, which a capo's offer needs, none beside it
        let set = ColdRunUITests.text(ColdRunUITests.setUpLine, in: app)
        XCTAssertTrue(set.appears(within: 10), "set up")
        XCTAssertTrue(ColdRunUITests.keyUpOneFret(in: app).exists, "Key at the band's key")
        let tuning =
            " The band tuned to E♭ standard (half step down): keep your guitar in standard tuning."
        let moved = ColdRunUITests.text(
            beginning: "Key was up 2 frets (B minor)",
            ending: "the band's key on your guitar. For this run, play B♭m shapes with no capo."
                + tuning,
            in: app)
        XCTAssertTrue(moved.appears(within: 10), "Key's move to the band's key said, its key read")
        let capoOffer = NSPredicate(
            format: "label BEGINSWITH 'Use Capo' OR label == 'Take Capo Off'")
        XCTAssertFalse(
            app.buttons.matching(capoOffer).firstMatch.exists, "no capo offered for the run's Key")
        let easier = NSPredicate(
            format: "label BEGINSWITH 'Easier with' OR value BEGINSWITH 'Easier with'")
        XCTAssertFalse(app.staticTexts.matching(easier).firstMatch.exists, "nor named")

        // Act: a capo of the person's own, put on in Tuning and Capo, then
        // set up again
        app.buttons["Tuning and capo: E♭ standard (half step down)"].click()
        XCTAssertTrue(app.sheets.firstMatch.appears(within: 10), "Tuning and Capo open")
        XCTAssertFalse(
            app.sheets.buttons.matching(capoOffer).firstMatch.exists, "no capo offered there either"
        )
        let easiest = NSPredicate(
            format: "label BEGINSWITH 'Easiest' OR value BEGINSWITH 'Easiest' "
                + "OR label BEGINSWITH 'Keep your capo' OR value BEGINSWITH 'Keep your capo'")
        XCTAssertFalse(app.sheets.staticTexts.matching(easiest).firstMatch.exists, "nor named")
        app.sheets.buttons["Raise Your capo"].click()
        app.sheets.buttons["Done"].click()
        let setUp = app.buttons["Set Up for the Cold Run"]
        XCTAssertTrue(setUp.appears(within: 5), "Key off the band's key with the capo")
        setUp.click()

        // Assert: the capo left theirs, Key at the band's key with it,
        // the recording's, and the shapes behind it named
        XCTAssertTrue(setUp.disappears(within: 5), "set up again")
        let again =
            "Key was up 2 frets (B minor): the band plays in its own key, A minor, for this run. "
            + "Play G♯m shapes with your capo on fret 1."
        XCTAssertTrue(ColdRunUITests.text(again, in: app).exists, "Key's move, the capo theirs")

        // Act: over to Play and back, which opens the step's player again,
        // knowing no capo
        app.goToPlay()
        app.outlines["Songs"].staticTexts["Today"].click()

        // Assert: the band's key with no capo, and its shapes named
        XCTAssertTrue(moved.appears(within: 10), "the shapes to play with no capo named again")

        // Act: the cold run
        app.buttons["Clean"].click()

        // Assert: the person's own Key back, nothing said of the capo
        XCTAssertTrue(ColdRunUITests.keyUp(frets: 2, in: app).appears(within: 5), "Key back")
        let back = "Key is back up 2 frets (B minor), as you had it."
        XCTAssertTrue(ColdRunUITests.text(back, in: app).exists, "Key's return said")
    }

    /// A song the band played tuned down, with Key where it makes up for
    /// that on a standard guitar, is in the band's key: set up as it is,
    /// counted, and kept as a cold run in the journal. The only checks of
    /// the app's glue into the band's key, whose rules `SongTuningTests`,
    /// `HowPlayedTests` and `RepKeyShiftTests` pin: `isInTheBandsKey` in the
    /// set-up and its hold, `bandsKey` in `HowPlayed(showing:)`, and
    /// `keyOffTheBands` in the journal's record of the run.
    @MainActor
    func testAColdRunWithKeyMakingUpForTheBandsTuningCounts() throws {
        // Arrange: Flat Song 120, played in E♭ standard, held at full speed
        // yesterday, kept with Key up 1 fret: the band's key on a
        // standard guitar
        let app = FixtureLibrary(
            songs: ["Flat Song 120"], heldAtFullSpeed: ("Flat Song 120", 120)
        ).launch()
        app.outlines["Songs"].staticTexts["Flat Song 120"].click()
        XCTAssertTrue(app.buttons["Raise Key"].appears(within: 10), "the song open")
        ColdRunUITests.keyControl("Raise Key", in: app).click()
        XCTAssertTrue(ColdRunUITests.keyUpOneFret(in: app).appears(within: 5), "Key up 1 fret")
        app.outlines["Songs"].staticTexts["Today"].click()

        // Act: its cold run, as the step begins
        app.startSession(song: "Flat Song 120")

        // Assert: set up with Key as it was, and why it sits there, the
        // song's key named once the step's player has read it
        let set = ColdRunUITests.text(ColdRunUITests.setUpLine, in: app)
        XCTAssertTrue(set.appears(within: 10), "set up in the band's key")
        let why =
            "Key is up 1 fret (B♭ minor), the band's key on your guitar. The band tuned to E♭ "
            + "standard (half step down): keep your guitar in standard tuning."
        XCTAssertTrue(
            ColdRunUITests.text(why, in: app).appears(within: 10),
            "why Key sits there, its key named")
        XCTAssertTrue(ColdRunUITests.keyUpOneFret(in: app).exists, "Key left where it was")

        // Act: the cold run, clean
        app.buttons["Clean"].click()

        // Assert: the day counted
        let counted =
            "Day 1 of 2 counted. A clean cold run on another day, the first time you play it "
            + "that day, and you can play Flat Song 120."
        XCTAssertTrue(ColdRunUITests.text(counted, in: app).appears(within: 5), "the day counted")

        // Act: to Progress
        app.stopSession()
        if app.sheets.radioButtons["About Right"].exists {
            app.sheets.radioButtons["About Right"].click()
        }
        app.sheets.buttons["Done"].click()
        app.outlines["Songs"].staticTexts["Progress"].click()

        // Assert: kept as a cold run in the band's key
        let kept = app.staticTexts.matching(
            NSPredicate(
                format: "label CONTAINS 'Day 1 of 2 counted.' OR value CONTAINS "
                    + "'Day 1 of 2 counted.'")
        ).firstMatch
        XCTAssertTrue(kept.appears(within: 10), "the cold run kept, in Progress")
    }

    /// A pass partly off the band's key is off it, however it ends: Key
    /// raised off it as the cold run plays, then lowered to the band's key
    /// on a standard-tuned guitar before Clean, and the run's line says
    /// the move off it, as a run that can't count. The only check of the
    /// player noting each stretch it plays with the band's key
    /// (`notePlayed`), whose rule `PlayedSinceLastRunTests` pins.
    @MainActor
    func testAPassPartlyOffTheBandsKeyIsSaidAsOffIt() throws {
        // Arrange: a 64-second song in E♭ standard, held at full speed
        // yesterday, its cold run set up in the song's own key, and playing
        let app = FixtureLibrary(
            songs: ["Long Flat Song 120"], heldAtFullSpeed: ("Long Flat Song 120", 120)
        ).launch()
        app.startSession(song: "Long Flat Song 120")
        let set = ColdRunUITests.text(ColdRunUITests.setUpLine, in: app)
        XCTAssertTrue(set.appears(within: 10), "set up")
        _ = ColdRunUITests.keyControl("Raise Key", in: app)
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(ColdRunUITests.playheadIntoTheSong(in: app).appears(within: 20), "playing")

        // Act: two frets up for a few seconds of it, then down one, to the
        // band's key on a standard-tuned guitar, and marked clean
        ColdRunUITests.keyControl("Raise Key", in: app).click()
        ColdRunUITests.keyControl("Raise Key", in: app).click()
        XCTAssertTrue(Self.playhead(atLeast: 6, in: app).appears(within: 20), "played higher")
        ColdRunUITests.keyControl("Lower Key", in: app).click()
        XCTAssertTrue(ColdRunUITests.keyUpOneFret(in: app).appears(within: 5), "the band's key")
        XCTAssertTrue(Self.playhead(atLeast: 8, in: app).appears(within: 20), "played there")
        app.buttons["Clean"].click()

        // Assert: a clean run, said with Key's move off the band's key
        let offTheBandsKey = app.staticTexts.matching(
            NSPredicate(
                format: "(label BEGINSWITH 'Cold run: clean' AND label CONTAINS ', with Key ') OR "
                    + "(value BEGINSWITH 'Cold run: clean' AND value CONTAINS ', with Key ')")
        ).firstMatch
        XCTAssertTrue(offTheBandsKey.appears(within: 5), "the run's line, with Key's move")
    }

    /// Only the drums soloed leaves the band out with the guitar: the run
    /// can't count, and the coach says that, not that the guitar is back.
    /// Bring the Band Back holds the band for the run again, and the solo,
    /// the person's own, comes back after it.
    @MainActor
    func testADrumsSoloAfterTheSetUpSaysTheBandMustBeHeard() throws {
        // Arrange: Song 120's cold run set up
        let app = FixtureLibrary(songs: ["Song 120"], heldAtFullSpeed: ("Song 120", 120)).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(app.buttons["Bring the Guitar Back"].appears(within: 10), "set up")

        // Act: the drums soloed
        ColdRunUITests.showMixer(in: app)
        app.switches["Solo Drums"].click()

        // Assert: the band asked for, not the guitar said to be back
        let band =
            "Your mix has the drums soloed: drums, bass and vocals all need to be heard for this "
            + "run to count."
        XCTAssertTrue(ColdRunUITests.text(band, in: app).appears(within: 5), "the band asked for")
        XCTAssertFalse(
            ColdRunUITests.text(ColdRunUITests.keptOnLine, in: app).exists, "the guitar isn't back")

        // Act: the band brought back
        app.buttons["Bring the Band Back"].click()

        // Assert: set up again, for this run, the mixer showing the band
        let again = ColdRunUITests.setUpLine + " For this run only: nothing soloed."
        XCTAssertTrue(ColdRunUITests.text(again, in: app).appears(within: 5), "set up again")
        XCTAssertEqual(app.switches["Solo Drums"].value as? Int, 0, "the band heard")

        // Act: the cold run
        app.buttons["Clean"].click()

        // Assert: the person's solo back in the mix after it
        XCTAssertTrue(
            app.switches["Solo Drums"].satisfies(within: 5) { $0.value as? Int == 1 },
            "the solo kept in the mix")
    }

    /// Clean, Miss and what counts as clean stay in view under every line
    /// the set-up says: pinned under the steps, Key's move back and a run
    /// for the teacher armed no longer push them below the panel's foot.
    /// What to do on losing your place scrolls with the steps, the last of
    /// the cold run's own lines, after its why and before its help, so the
    /// pinned row takes no more of the panel than it must. Along the way,
    /// Clean and Miss keep their place as the cold run is marked, and its
    /// line goes.
    @MainActor
    func testTheMarksStayInViewUnderEveryLineOfTheSetUp() throws {
        // Arrange: a cold run that can count, set up again after Raise
        // Key, so the set-up says where Key was
        let app = ColdRunUITests.setUpForAColdRunThatCanCount()
        ColdRunUITests.keyControl("Raise Key", in: app).click()
        app.buttons["Set Up for the Cold Run"].click()
        XCTAssertTrue(app.buttons["Set Up for the Cold Run"].disappears(within: 5), "set up again")
        // Its keys named once the song's is read, a line longer: reached
        // for before, Record would move as the click came
        let moved =
            "Key was up 1 fret (B♭ minor): the band plays in its own key, A minor, for this run. "
            + "For this run, play Am shapes with no capo."
        XCTAssertTrue(ColdRunUITests.text(moved, in: app).appears(within: 10), "Key's move said")

        // Act: a run for the teacher armed, scrolled to as a person would
        // where the screen leaves it out of view
        let record = app.checkBoxes["Record this run for your teacher"]
        let steps = app.scrollViews.containing(
            .checkBox, identifier: "Record this run for your teacher"
        ).firstMatch
        ColdRunUITests.scroll(steps, toShow: record)
        record.click()

        // Assert: armed, its line said, and the marks still in view
        XCTAssertTrue(
            ColdRunUITests.text(ColdRunUITests.armedLine, in: app).appears(within: 5), "armed")
        XCTAssertTrue(app.buttons["Clean"].isHittable, "Clean in view")
        XCTAssertTrue(app.buttons["Miss"].isHittable, "Miss in view")
        let cleanMeans = ColdRunUITests.text(beginning: "Clean: right notes", in: app)
        XCTAssertTrue(cleanMeans.isHittable, "what counts as clean, in view")
        XCTAssertLessThanOrEqual(
            cleanMeans.frame.maxY, app.buttons["Clean"].frame.minY,
            "what counts as clean right above the marks it decides")

        // Act: the steps scrolled to their foot
        let lostYourPlace = ColdRunUITests.text(beginning: "Lost your place?", in: app)
        ColdRunUITests.scroll(steps, toShow: lostYourPlace)

        // Assert: what to do on losing your place, the last of the cold
        // run's lines, after its why and before its help, over the marks
        let why = ColdRunUITests.text(beginning: "You've played Long Song 120 clean", in: app)
        XCTAssertGreaterThanOrEqual(
            lostYourPlace.frame.minY, why.frame.maxY, "the line on losing your place after why")
        XCTAssertLessThanOrEqual(
            lostYourPlace.frame.maxY, app.buttons["I'm Stuck"].frame.minY,
            "the line on losing your place before the help")
        XCTAssertLessThanOrEqual(
            lostYourPlace.frame.maxY, cleanMeans.frame.minY,
            "the line on losing your place above what counts as clean")
        XCTAssertTrue(app.buttons["Clean"].isHittable, "Clean in view under it")

        // Act: the cold run marked
        let cleanWas = app.buttons["Clean"].frame
        app.buttons["Clean"].click()

        // Assert: the line on losing your place gone, Clean and Miss where
        // the hand found them
        XCTAssertTrue(lostYourPlace.disappears(within: 5), "the cold run marked")
        XCTAssertEqual(
            app.buttons["Clean"].frame.minY, cleanWas.minY, accuracy: 1, "Clean kept its place")
    }

    /// The playhead's time once the song is `seconds` (2 to 9) seconds in
    /// or more, within its first minute.
    @MainActor
    private static func playhead(atLeast seconds: Int, in app: XCUIApplication) -> XCUIElement {
        let time = "0:(0[\(seconds)-9]|[1-5][0-9])"
        return app.staticTexts.matching(
            NSPredicate(format: "label MATCHES %@ OR value MATCHES %@", time, time)
        ).firstMatch
    }
}

/// The steps two of its tests share.
extension ColdRunSetUpUITests {
    /// Key's line as a cold run holds Key and the capo moved from Key up
    /// 1 fret with a capo on fret 1.
    fileprivate static let keyAndCapoMoved =
        "Key was up 1 fret (B♭ minor): the band plays in its own key, A minor, for this run. "
        + "Take your capo off and play Am shapes."

    /// Song 120 kept with Key up 1 fret, held at full speed yesterday, ten
    /// minutes on it; a capo for Key's shapes put on at the step after the
    /// cold run, which coming back holds off, Key at the band's.
    @MainActor
    fileprivate static func holdKeyAndTheCapoForTheColdRun(
        file: StaticString = #filePath, line: UInt = #line
    ) -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song 120"], heldAtFullSpeed: ("Song 120", 120)).launch()
        app.outlines["Songs"].staticTexts["Song 120"].click()
        let raiseKey = app.buttons["Raise Key"]
        XCTAssertTrue(raiseKey.appears(within: 10), "the song open", file: file, line: line)
        ColdRunUITests.keyControl("Raise Key", in: app).click()
        let upOne = ColdRunUITests.keyUpOneFret(in: app)
        XCTAssertTrue(upOne.appears(within: 5), "Key up 1 fret", file: file, line: line)
        app.outlines["Songs"].staticTexts["Today"].click()
        app.startSession("10 min", song: "Song 120")
        ColdRunUITests.goOnToTheSongsStep(in: app)
        let setUp = app.buttons["Bring the Guitar Back"]
        XCTAssertTrue(setUp.appears(within: 10), "set up", file: file, line: line)
        XCTAssertFalse(upOne.exists, "Key at the song's own", file: file, line: line)
        app.typeKey(.rightArrow, modifierFlags: .command)
        let useCapo = app.buttons["Use Capo 1"].firstMatch
        XCTAssertTrue(useCapo.appears(within: 5), "a capo for Key's shapes", file: file, line: line)
        ColdRunUITests.keyControl("Use Capo 1", in: app).click()
        app.typeKey(.leftArrow, modifierFlags: .command)
        let moved = ColdRunUITests.text(keyAndCapoMoved, in: app)
        XCTAssertTrue(moved.appears(within: 10), "the capo held", file: file, line: line)
        return app
    }
}
