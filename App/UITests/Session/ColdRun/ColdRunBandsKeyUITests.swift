import XCTest

/// A cold run on a song the band played tuned down holds Key at the
/// band's key on the person's guitar, worked out again as the capo moves,
/// and counts there; a pass partly off it is off it (docs/design.md, *The
/// method*). The helpers are ``ColdRunUITests``'.
final class ColdRunBandsKeyUITests: UITestCase {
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
            ending: "the band's key on your guitar. Play B♭m shapes with no capo."
                + tuning,
            in: app)
        XCTAssertTrue(moved.appears(within: 10), "Key's move to the band's key said, its key read")
        let capoOffer = NSPredicate(
            format: "label BEGINSWITH 'Use Capo' OR label == 'Take Capo Off'")
        XCTAssertFalse(
            app.buttons.matching(capoOffer).firstMatch.exists, "no capo offered for the run's Key")
        let easier = NSPredicate(
            format: "label BEGINSWITH 'Easier with' OR value BEGINSWITH 'Easier with' "
                + "OR label BEGINSWITH 'Easiest with' OR value BEGINSWITH 'Easiest with'")
        XCTAssertFalse(app.staticTexts.matching(easier).firstMatch.exists, "nor named")

        // Act: a capo of the person's own, put on in Tuning and Capo, then
        // set up again
        app.buttons["Tuning and capo: E♭ standard (half step down)"].click()
        XCTAssertTrue(app.sheets.firstMatch.appears(within: 10), "Tuning and Capo open")
        XCTAssertFalse(
            app.sheets.buttons.matching(capoOffer).firstMatch.exists, "no capo offered there either"
        )
        let named = NSPredicate(
            format: "label BEGINSWITH 'Easiest' OR value BEGINSWITH 'Easiest' "
                + "OR label BEGINSWITH 'Easier' OR value BEGINSWITH 'Easier' "
                + "OR label BEGINSWITH 'Keep your capo' OR value BEGINSWITH 'Keep your capo'")
        XCTAssertFalse(app.sheets.staticTexts.matching(named).firstMatch.exists, "nor named")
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

    /// Key moved for the cold run, then placed again at the person's own
    /// by a player opened again: Key kept up a fret, the band's key on a
    /// standard guitar, leaves the band's key once the person puts a capo
    /// of their own on fret 1, and Set Up moves it to the recording's; a
    /// player opened again on coming back knows no capo, so the person's
    /// own Key is the band's once more and nothing is moved. The run's end
    /// says nothing of Key coming back, and leaves it as the person had
    /// it. The only check of the session taking a player's nil move, after
    /// an earlier move, as nothing to give back
    /// (`SessionModel.holdTheTestSetUp` calling `TestSetUps.keyMoved`),
    /// whose rule `TestSetUpsTests` pins.
    @MainActor
    func testKeyPlacedAgainOnYourOwnIsNotGivenBack() throws {
        // Arrange: Flat Song 120, played in E♭ standard, kept with Key up
        // 1 fret, the band's key on a standard guitar, held at full speed
        // yesterday; in its cold run, a capo of the person's own put on
        // fret 1, which makes the recording's key the band's, and set up
        // again, moving Key there
        let song = "Flat Song 120"
        let app = FixtureLibrary(songs: [song], heldAtFullSpeed: (song, 120)).launch()
        app.outlines["Songs"].staticTexts[song].click()
        XCTAssertTrue(app.buttons["Raise Key"].appears(within: 10), "the song open")
        ColdRunUITests.keyControl("Raise Key", in: app).click()
        let upOne = ColdRunUITests.keyUpOneFret(in: app)
        XCTAssertTrue(upOne.appears(within: 5), "Key up 1 fret")
        app.outlines["Songs"].staticTexts["Today"].click()
        app.startSession(song: song)
        let set = ColdRunUITests.text(ColdRunUITests.setUpLine, in: app)
        XCTAssertTrue(set.appears(within: 10), "set up, Key left where it was")
        app.buttons["Tuning and capo: E♭ standard (half step down)"].click()
        XCTAssertTrue(app.sheets.firstMatch.appears(within: 10), "Tuning and Capo open")
        app.sheets.buttons["Raise Your capo"].click()
        app.sheets.buttons["Done"].click()
        let setUp = app.buttons["Set Up for the Cold Run"]
        XCTAssertTrue(setUp.appears(within: 5), "Key off the band's key with the capo")
        setUp.click()
        XCTAssertTrue(upOne.disappears(within: 5), "Key moved to the recording's for the run")

        // Act: over to Play and back, which opens the step's player again,
        // knowing no capo
        app.goToPlay()
        app.outlines["Songs"].staticTexts["Today"].click()

        // Assert: Key placed again at the person's own, the band's key
        // with no capo, said so once the key is read, and nothing moved
        let why =
            "Key is up 1 fret (B♭ minor), the band's key on your guitar. The band tuned to E♭ "
            + "standard (half step down): keep your guitar in standard tuning."
        XCTAssertTrue(
            ColdRunUITests.text(why, in: app).appears(within: 10), "Key at the person's own")
        XCTAssertTrue(upOne.exists, "Key up 1 fret")
        XCTAssertFalse(ColdRunUITests.text(beginning: "Key was", in: app).exists, "no move said")

        // Act: the cold run, clean
        app.buttons["Clean"].click()

        // Assert: the day counted, nothing said of Key coming back, and Key
        // left at the person's own
        let counted =
            "Day 1 of 2 counted. A clean cold run on another day, the first time you play it "
            + "that day, and you can play Flat Song 120."
        XCTAssertTrue(ColdRunUITests.text(counted, in: app).appears(within: 5), "the day counted")
        let back = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Key is back' OR value BEGINSWITH 'Key is back'"))
        XCTAssertFalse(back.firstMatch.exists, "nothing given back")
        XCTAssertTrue(upOne.exists, "Key left at the person's own")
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
