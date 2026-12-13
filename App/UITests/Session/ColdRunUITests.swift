import XCTest

/// The song's cold run, kept apart from its own chord changes: a step of
/// its own before them, the song's reps after (docs/design.md, *The
/// method*).
final class ColdRunUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launchToday() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        return app
    }

    @MainActor
    func testTheSongsOwnChangesComeBetweenItsColdRunAndItsReps() throws {
        // Arrange: Song A and its chord changes, a quarter of an hour
        let app = launchToday()
        app.chooseSong("Song A")
        app.chooseDrill("Chord changes")
        app.descendants(matching: .any)["15 min"].firstMatch.click()
        XCTAssertTrue(app.staticTexts["Your 15-minute plan"].appears(within: 5))

        // Act
        app.buttons["Edit Plan…"].click()

        // Assert: the cold run, before the drill warms the song up, then the
        // changes, then the song; each a step of its own
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.staticTexts["Edit Plan"].appears(within: 5))
        let tops = ["Cold run", "Chord changes", "Song"].map { sheet.staticTexts[$0].frame.minY }
        XCTAssertEqual(tops, tops.sorted())
        XCTAssertEqual(Set(tops).count, tops.count, "each in a row of its own")
    }

    @MainActor
    func testTheColdRunComesBeforeTheSongsChangesAndItsRepsAfter() throws {
        // Arrange: a quarter of an hour on Song A and its chord changes, on
        // to the cold run after tuning and hearing it
        let app = launchToday()
        app.startSession("15 min", drills: ["Chord changes"])
        for _ in 0..<2 { app.typeKey(.rightArrow, modifierFlags: .command) }
        let coldRunStep = app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Step 3 of 7: Cold run'"))
        XCTAssertTrue(coldRunStep.firstMatch.appears(within: 5))

        // Act: the cold run
        app.buttons["Clean"].click()

        // Assert: that one run, and nothing more to play in the step
        XCTAssertTrue(
            app.staticTexts["That's today's cold run. Go on with Next Step (⌘→)."]
                .appears(within: 5))
        XCTAssertFalse(app.buttons["Clean"].exists)
        XCTAssertFalse(app.buttons["I'm Stuck"].exists)
        try app.auditAccessibility()

        // Act: on to the changes, then to the song
        app.typeKey(.rightArrow, modifierFlags: .command)
        let changes = app.buttons["Add Chords…"].appears(within: 5)
        app.typeKey(.rightArrow, modifierFlags: .command)

        // Assert: the song's reps open warm, the cold run played
        XCTAssertTrue(changes)
        XCTAssertTrue(
            app.staticTexts[
                "First run: play it once, straight through. It counts toward 5 clean in a row."
            ]
            .appears(within: 5))
    }

    @MainActor
    func testAColdRunNotCleanIsSaidToBeNormal() throws {
        // Arrange: a session on Song A, its cold run asked for
        let app = launchToday()
        app.startSession()
        XCTAssertTrue(app.buttons["Miss"].appears(within: 10))

        // Act
        app.buttons["Miss"].click()

        // Assert: what a missed cold run is for, under how it went
        let normal = "That's normal for a cold run: it shows what to work on today."
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", normal, normal)
            ).firstMatch.appears(within: 5))
    }

    @MainActor
    func testAColdRunThatCanCountStartsSetUpAndCanKeepTheGuitarOn() throws {
        // Arrange: Song 120 held at full speed yesterday
        let app = FixtureLibrary(songs: ["Song 120"], heldAtFullSpeed: ("Song 120", 120)).launch()

        // Act: its cold run due
        app.startSession(song: "Song 120")

        // Assert: set up as it counts before the first note, and said
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "the song loaded")
        XCTAssertTrue(Self.text(Self.setUpLine, in: app).appears(within: 5))
        XCTAssertFalse(app.buttons["Set Full Speed, Guitar Off"].exists)
        try app.auditAccessibility()

        // Act: the guitar brought back
        app.buttons["Bring the Guitar Back"].click()

        // Assert: heard, the run practice, and the guitar can go off again
        XCTAssertTrue(app.buttons["Turn the Guitar Off"].appears(within: 5))
        XCTAssertTrue(Self.text(Self.keptOnLine, in: app).exists)
        XCTAssertFalse(Self.text(Self.setUpLine, in: app).exists)
        XCTAssertFalse(app.checkBoxes["Record this run for your teacher"].isEnabled)
    }

    /// What the coach says of a cold run that can count, set up as its
    /// step began.
    private static let setUpLine =
        "Set for today's cold run, day 1 of 2: full speed, the song's own key, guitar off. "
        + "Play the guitar part yourself."

    /// What it says with the guitar brought back.
    private static let keptOnLine =
        "Guitar back on: this run is practice, and won't count toward playing the song alone."

    @MainActor
    func testAColdRunThatCanCountSaysSoAndSetsTheSongUp() throws {
        // Arrange: Song 120 held at full speed yesterday, its cold run asked
        // for
        let app = FixtureLibrary(songs: ["Song 120"], heldAtFullSpeed: ("Song 120", 120)).launch()
        app.startSession(song: "Song 120")
        let canCount =
            "You've played Song 120 5 clean in a row at full speed, so the cold run is the test: "
            + "clean at full speed, in the song's own key, with its guitar off, on 2 different "
            + "days means you can play it."
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", canCount, canCount)
            ).firstMatch.appears(within: 10))
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "the song loaded")
        XCTAssertTrue(app.buttons["Bring the Guitar Back"].appears(within: 5), "set up")
        Self.waitForTheSongsKey(in: app)
        app.buttons["Raise Key"].click()

        // Act: set up again, as it says
        app.buttons["Set Full Speed, Guitar Off"].click()

        // Assert: set up, so the button goes, saying what is off and where
        // Key was
        XCTAssertTrue(app.buttons["Set Full Speed, Guitar Off"].disappears(within: 5))
        let movedBack =
            Self.setUpLine + " Key was a half step up: retune first if your guitar was tuned "
            + "to match it."
        XCTAssertTrue(Self.text(movedBack, in: app).exists)

        // Act: the cold run
        app.buttons["Clean"].click()

        // Assert: played as one that counts, in the band's key
        let said = "Cold run: clean at full speed (120 BPM), with the song's guitar off"
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", said, said)
            ).firstMatch.appears(within: 5))
    }

    @MainActor
    func testAColdRunWithKeyMovedIsntADayOfPlayingTheSongAlone() throws {
        // Arrange: Song 120 held at full speed yesterday, set up for a cold
        // run that can count, then its key raised
        let app = FixtureLibrary(songs: ["Song 120"], heldAtFullSpeed: ("Song 120", 120)).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "the song loaded")
        XCTAssertTrue(app.buttons["Bring the Guitar Back"].appears(within: 5))
        Self.waitForTheSongsKey(in: app)
        app.buttons["Raise Key"].click()
        XCTAssertTrue(app.buttons["Set Full Speed, Guitar Off"].appears(within: 5))

        // Act: the cold run, clean, and the session saved
        app.buttons["Clean"].click()
        app.finishSession()

        // Assert: not the song in the band's key, so not a day of it
        let day = app.sheets.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "day 1 of", "day 1 of"))
        XCTAssertFalse(day.firstMatch.exists)
    }

    @MainActor
    func testARunForTheTeacherIsArmedThenPlayedAndRecordedUntilItIsMarked() throws {
        // Arrange: a 64-second song held at full speed yesterday, set up
        // for a cold run that can count
        let app = Self.setUpForAColdRunThatCanCount()

        // Act: arm it
        app.checkBoxes["Record this run for your teacher"].click()

        // Assert: nothing recorded until Play, which it says
        XCTAssertTrue(Self.text(Self.armedLine, in: app).appears(within: 5))
        XCTAssertFalse(app.buttons["Stop Recording"].exists)
        XCTAssertFalse(Self.playheadIntoTheSong(in: app).exists)

        // Act: Play, by its key, and into the song past its count-in
        app.typeKey(" ", modifierFlags: [])

        // Assert: recording from the count-in on
        XCTAssertTrue(app.buttons["Stop Recording"].appears(within: 5))
        XCTAssertTrue(Self.playheadIntoTheSong(in: app).appears(within: 20))

        // Act: the run is marked
        app.typeKey(.return, modifierFlags: [])

        // Assert: the take stopped with it, the song playing on, and was
        // kept for the report
        XCTAssertTrue(app.buttons["Stop Recording"].disappears(within: 5))
        XCTAssertTrue(app.buttons["Pause"].exists, "the song plays on")
        let take = app.checkBoxes.matching(NSPredicate(format: "label BEGINSWITH 'Take 1, from '"))
        XCTAssertTrue(take.firstMatch.appears(within: 10))
    }

    @MainActor
    func testARunForTheTeacherSetUpOtherwiseMidRunStopsItsTake() throws {
        // Arrange: the run for the teacher under way
        let app = Self.setUpForAColdRunThatCanCount()
        app.checkBoxes["Record this run for your teacher"].click()
        XCTAssertTrue(Self.text(Self.armedLine, in: app).appears(within: 5))
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(app.buttons["Stop Recording"].appears(within: 5))
        XCTAssertTrue(Self.playheadIntoTheSong(in: app).appears(within: 20))

        // Act: the song in another key, which isn't the run the take is for
        app.buttons["Raise Key"].click()

        // Assert: the take stopped there, and was kept
        XCTAssertTrue(app.buttons["Stop Recording"].disappears(within: 5))
        let take = app.checkBoxes.matching(NSPredicate(format: "label BEGINSWITH 'Take 1, from '"))
        XCTAssertTrue(take.firstMatch.appears(within: 10))
    }

    @MainActor
    func testPausingInTheRunsCountInLeavesItArmedForTheNextPlay() throws {
        // Arrange: the run for the teacher armed, Play counting it in
        let app = Self.setUpForAColdRunThatCanCount()
        app.checkBoxes["Record this run for your teacher"].click()
        XCTAssertTrue(Self.text(Self.armedLine, in: app).appears(within: 5))
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(app.buttons["Stop Recording"].appears(within: 5))

        // Act: paused in the two bars counted in, before the song comes in
        app.typeKey(" ", modifierFlags: [])

        // Assert: no take, and armed again, so the next Play counts in
        XCTAssertTrue(app.buttons["Stop Recording"].disappears(within: 5))
        XCTAssertTrue(Self.text(Self.armedLine, in: app).appears(within: 5))
        XCTAssertEqual(
            app.checkBoxes["Record this run for your teacher"].value as? Int, 1, "checked")
        let take = app.checkBoxes.matching(NSPredicate(format: "label BEGINSWITH 'Take 1, from '"))
        XCTAssertFalse(take.firstMatch.exists)
    }

    @MainActor
    func testTheSessionMenuArmsARunForTheTeacher() throws {
        // Arrange
        let app = Self.setUpForAColdRunThatCanCount()

        // Act
        app.menuBars.menuBarItems["Session"].click()
        app.menuItems["Record This Run for Your Teacher"].click()

        // Assert
        XCTAssertTrue(Self.text(Self.armedLine, in: app).appears(within: 5))
        XCTAssertEqual(
            app.checkBoxes["Record this run for your teacher"].value as? Int, 1, "checked")
    }

    @MainActor
    func testAColdRunWithKeyMovedSaysHowFar() throws {
        // Arrange: a session on Song 120, loaded, its key raised a half step
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "the song loaded")
        Self.waitForTheSongsKey(in: app)
        app.buttons["Raise Key"].click()

        // Act
        app.buttons["Clean"].click()

        // Assert: not the song in the band's key, so it says so
        let said = "Cold run: clean at full speed (120 BPM), with Key a half step up"
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", said, said)
            ).firstMatch.appears(within: 5))
    }

    @MainActor
    func testAColdRunThatCanCountAsksOnlyForFullSpeedAfterASlowerDay() throws {
        // Arrange: Song 120 held at full speed two days ago, at 110 yesterday
        let app = FixtureLibrary(
            songs: ["Song 120"], heldAtFullSpeed: ("Song 120", 120), heldSlowerYesterday: true
        ).launch()

        // Act
        app.startSession(song: "Song 120")

        // Assert: one tempo asked for, full speed, not the slower day's
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "the song loaded")
        XCTAssertTrue(app.buttons["Bring the Guitar Back"].appears(within: 5))
        XCTAssertFalse(app.buttons["Set 110 BPM"].exists)
    }

    @MainActor
    func testAColdRunSlowerThanWhereTheSongWasLeftOffSaysWhere() throws {
        // Arrange: Song 120 held at full speed yesterday, slowed today
        let app = FixtureLibrary(songs: ["Song 120"], heldAtFullSpeed: ("Song 120", 120)).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "its tempo known")
        XCTAssertTrue(app.buttons["Bring the Guitar Back"].appears(within: 5), "set up")
        app.typeKey("-", modifierFlags: [])
        XCTAssertTrue(app.staticTexts["95%"].appears(within: 5))

        // Act
        app.buttons["Clean"].click()

        // Assert: clean, but under where it was left off, which it didn't
        // test; its guitar off, as the step set it up
        let said =
            "Cold run: clean at 114 of 120 BPM, with the song's guitar off; you left off at "
            + "120 BPM. It didn't test that tempo: start your reps at 114, then 120."
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", said, said)
            ).firstMatch.appears(within: 5))
    }

    @MainActor
    func testTheColdRunStartsAtTheTempoTheSongWasLeftOffAt() throws {
        // Arrange: Song 120 held at 110 yesterday, under its full speed
        let app = FixtureLibrary(songs: ["Song 120"], heldUnderFullSpeed: ("Song 120", 110))
            .launch()

        // Act
        app.startSession(song: "Song 120")

        // Assert: set to 110 of 120 BPM, with nothing left to set
        XCTAssertTrue(app.staticTexts["92%"].appears(within: 10))
        XCTAssertFalse(app.buttons["Set 110 BPM"].exists)
    }

    @MainActor
    func testAColdRunMissedAtFullSpeedSaysHowToPlayTheReps() throws {
        // Arrange: Song 120 held at full speed yesterday, set up for a cold
        // run that can count
        let app = FixtureLibrary(songs: ["Song 120"], heldAtFullSpeed: ("Song 120", 120)).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "the song loaded")
        XCTAssertTrue(app.buttons["Bring the Guitar Back"].appears(within: 5), "set up")

        // Act
        app.buttons["Miss"].click()

        // Assert: the tempo and the guitar for the reps, named
        let said =
            "Play your reps at full speed (120 BPM) with the song's guitar still off, as the next "
            + "cold run will be."
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", said, said)
            ).firstMatch.appears(within: 5))
    }
}

/// What the cold run tests share: finding what is said and shown, and
/// a song set up for its cold run.
private extension ColdRunUITests {
    /// The text `said`, as its label or value.
    @MainActor
    static func text(_ said: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label == %@ OR value == %@", said, said))
            .firstMatch
    }

    /// The playhead's time once the song is two seconds in, read as any
    /// time from 0:02 to 0:59: waiting for "0:02" alone missed the one
    /// second it showed on a slow runner. The only other time shown is
    /// the 64-second song's length, 1:04.
    @MainActor
    static func playheadIntoTheSong(in app: XCUIApplication) -> XCUIElement {
        let time = "0:(0[2-9]|[1-5][0-9])"
        return app.staticTexts.matching(
            NSPredicate(format: "label MATCHES %@ OR value MATCHES %@", time, time)
        ).firstMatch
    }

    /// What the coach says once a run for the teacher is armed.
    static let armedLine =
        "Press Play: two bars count in, then the song plays from the top as you're recorded."

    /// Waits for the key the player finds in the song once it loads: the
    /// line saying it pushes the controls below it down a line, so a click
    /// on one before it shows lands where the control was.
    @MainActor
    private static func waitForTheSongsKey(in app: XCUIApplication) {
        let found = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Probably ' OR value BEGINSWITH 'Probably '"))
        XCTAssertTrue(found.firstMatch.appears(within: 10), "the song's key found")
    }

    /// A session on a 64-second song held at full speed yesterday, set up
    /// for a cold run that can count.
    @MainActor
    static func setUpForAColdRunThatCanCount() -> XCUIApplication {
        let app = FixtureLibrary(
            songs: ["Long Song 120"], heldAtFullSpeed: ("Long Song 120", 120)
        ).launch()
        app.startSession(song: "Long Song 120")
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "the song loaded")
        XCTAssertTrue(app.buttons["Bring the Guitar Back"].appears(within: 5), "set up")
        return app
    }
}
