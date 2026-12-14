import XCTest

/// The song's cold run, kept apart from its own chord changes: a step of
/// its own before them, the song's reps after (docs/design.md, *The
/// method*).
final class ColdRunUITests: UITestCase {
    @MainActor
    private func launchToday() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        return app
    }

    /// The session runs the plan's cold run, the song's chord changes and
    /// the song in that order, the song's step asking for a first run, not
    /// another cold run. The order the plan makes them in is pinned by
    /// `ColdRunPlanTests.theSongsColdRunComesBeforeItsOwnChangesAndItsRepsAfter`.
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
    func testAColdRunThatCanCountStartsSetUpAndCanKeepTheGuitarOn() throws {
        // Arrange: Song 120 held at full speed yesterday
        let app = FixtureLibrary(songs: ["Song 120"], heldAtFullSpeed: ("Song 120", 120)).launch()

        // Act: its cold run due
        app.startSession(song: "Song 120")

        // Assert: set up as it counts before the first note, and said
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "the song loaded")
        XCTAssertTrue(Self.text(Self.setUpLine, in: app).appears(within: 5))
        XCTAssertFalse(Self.text(Self.dayLine, in: app).exists, "the day in the first's reason")
        XCTAssertFalse(app.buttons["Set Up for the Cold Run"].exists)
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
    static let setUpLine =
        "Set for today's cold run: full speed (about 120 BPM), in the song's own key, with the "
        + "song's guitar off. Play the guitar part yourself."

    /// Which day it can be, said with the set-up after the song's first
    /// cold run, whose reason says it.
    private static let dayLine =
        "Day 1 of 2: clean today and on another day, and you can play Song 120."

    /// What it says with the guitar brought back.
    static let keptOnLine =
        "Guitar back on: this run is practice, and won't count toward playing the song alone."

    @MainActor
    func testAColdRunThatCanCountSaysSoAndSetsTheSongUp() throws {
        // Arrange: Song 120 held at full speed yesterday, its cold run asked
        // for
        let app = FixtureLibrary(songs: ["Song 120"], heldAtFullSpeed: ("Song 120", 120)).launch()
        app.startSession(song: "Song 120")
        let canCount =
            "You've played Song 120 clean 5 times in a row at full speed. Now the test: a clean "
            + "cold run on 2 different days means you can play it."
        XCTAssertTrue(Self.text(canCount, in: app).appears(within: 10))
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "the song loaded")
        XCTAssertTrue(app.buttons["Bring the Guitar Back"].appears(within: 5), "set up")
        let lostYourPlace =
            "Lost your place? Keep going: come back in at the next verse or chorus, then mark it "
            + "a miss."
        XCTAssertTrue(Self.text(lostYourPlace, in: app).exists, "what to do on losing your place")
        app.buttons["Raise Key"].click()
        let off = Self.text(
            beginning: "Key is up 1 fret", ending: "so this run won't count toward the 2 days.",
            in: app)
        XCTAssertTrue(off.appears(within: 5), "what is off, said")

        // Act: set up again, as it says
        app.buttons["Set Up for the Cold Run"].click()

        // Assert: set up, so the button goes, saying where Key was and
        // what to undo
        XCTAssertTrue(app.buttons["Set Up for the Cold Run"].disappears(within: 5))
        let movedBack = Self.text(
            beginning: Self.setUpLine + " Key was up 1 fret",
            ending: "If you tuned or put a capo on to match, undo that first.", in: app)
        XCTAssertTrue(movedBack.exists, "where Key was, and what to undo")

        // Assert: the bar's count waits for the cold run, none of it
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(
                    format: "(label BEGINSWITH 'Step ' AND label CONTAINS 'Cold run' "
                        + "AND NOT label CONTAINS 'in a row') OR (value BEGINSWITH 'Step ' "
                        + "AND value CONTAINS 'Cold run' AND NOT value CONTAINS 'in a row')")
            ).firstMatch.exists, "the bar's count slot says the cold run, not 0 in a row")

        // Act: the cold run
        app.buttons["Clean"].click()

        // Assert: played as one that counts, in the band's key; then Key
        // back where the person had it
        let said = "Cold run: clean at full speed (about 120 BPM), with the song's guitar off"
        XCTAssertTrue(Self.text(said, in: app).appears(within: 5))
        let counted =
            "Day 1 of 2 counted. A clean cold run on another day, the first time you play it "
            + "that day, and you can play Song 120."
        XCTAssertTrue(Self.text(counted, in: app).exists, "the day counted, said")
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(
                    format: "(label BEGINSWITH 'Step ' AND label CONTAINS 'in a row') OR "
                        + "(value BEGINSWITH 'Step ' AND value CONTAINS 'in a row')")
            ).firstMatch.exists, "the bar's count, of clean in a row")
        XCTAssertTrue(Self.keyUpOneFret(in: app).appears(within: 5), "Key back up a fret")
        let back = Self.text(beginning: "Key is back up 1 fret", in: app)
        XCTAssertTrue(back.exists, "Key's return said")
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

    /// The only check that the player pauses a run counting in as its
    /// own (`PlayerModel` calling `SongPlayback.pauseCountingIn`), whose
    /// rule `SongPlaybackRunTests.pausingInTheRunsCountInArmsItAgainUnmade`
    /// pins.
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

    /// The only check that the player's Key reaches how the session says
    /// a run was played (`SessionModel.songPlaying`); the words are pinned
    /// by `HowPlayedTests.aRunWithKeyMovedSaysHowFar`, and that such a run
    /// is no day of playing the song alone by
    /// `ColdRunTests.aColdRunWithKeyMovedIsntADayOfPlayingTheSongAlone`.
    /// Along the way, the capo Key's row offers stays whole in the
    /// session's narrow player column.
    @MainActor
    func testAColdRunWithKeyMovedSaysHowFar() throws {
        // Arrange: a session on Song 120, loaded
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        app.startSession(song: "Song 120")
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "the song loaded")

        // Act: Key raised a half step, into B♭ minor, easier with a capo
        app.buttons["Raise Key"].click()

        // Assert: the capo offered whole, under Key where the column is
        // narrow, not squeezed to an empty button beside it
        let capoSaid = Self.text(beginning: "Or capo 1 and play", in: app)
        XCTAssertTrue(capoSaid.appears(within: 5), "the capo's shapes said")
        XCTAssertGreaterThan(
            capoSaid.frame.width, capoSaid.frame.height,
            "the capo's line not squeezed to a column (\(capoSaid.frame))")
        XCTAssertTrue(capoSaid.isHittable, "the capo's line in view, Key's row not stretched")
        XCTAssertTrue(app.buttons["Use Capo 1"].isHittable, "Use Capo 1 in view")

        // Act: the cold run
        app.buttons["Clean"].click()

        // Assert: not the song in the band's key, so it says so
        let said = "Cold run: clean at full speed (about 120 BPM), with Key a half step up"
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", said, said)
            ).firstMatch.appears(within: 5))
    }

    /// The only check that the cold run's line reads where the song was
    /// left off from the journal (`SessionModel.firstRunSaid(inStep:)`);
    /// the words are pinned by
    /// `ColdRunTests.aCleanColdRunSlowerThanWhereTheSongWasLeftOffSaysWhere`.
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
            "Cold run: clean at about 114 of 120 BPM, with the song's guitar off; you left off "
            + "at about 120 BPM. It didn't test that tempo: start your reps at 114, then 120."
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

    /// Along the way, the miss is said to be normal for a cold run, as
    /// the coach says of any missed cold run.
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

        // Assert: what a missed cold run is for, under how it went; then
        // full speed and the guitar for the reps, the tempo not said again
        let normal = "That's normal for a cold run: it shows what to work on today."
        XCTAssertTrue(Self.text(normal, in: app).appears(within: 5))
        let said = "Play your reps at full speed with the song's guitar still off."
        XCTAssertTrue(Self.text(said, in: app).appears(within: 5))
    }
}

/// What the cold run tests share: finding what is said and shown, and
/// a song set up for its cold run.
extension ColdRunUITests {
    /// Opens the mixer, unless it shows.
    @MainActor
    static func showMixer(in app: XCUIApplication) {
        guard !app.switches["Mute Vocals"].exists else { return }
        app.buttons["Show Mixer"].click()
        XCTAssertTrue(app.switches["Mute Vocals"].appears(within: 5), "the mixer open")
    }

    /// The Key control, up 1 fret.
    @MainActor
    static func keyUpOneFret(in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(
            NSPredicate(format: "label == 'Key' AND value ENDSWITH[c] 'up 1 fret'")
        ).firstMatch
    }

    /// Scrolls `page` until `element` is in sight, its middle brought to
    /// the page's, as a person scrolls to it, and checks it is. A click
    /// doesn't scroll, and `isHittable` says yes to a control the scroll
    /// clips, so a click on one out of sight lands on what covers it: on
    /// CI, whose scroll bars always show and narrow the steps' text, Record
    /// went under the marks' row, and its click armed nothing.
    @MainActor
    static func scroll(
        _ page: XCUIElement, toShow element: XCUIElement, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertTrue(element.appears(within: 5), "\(element) there", file: file, line: line)
        for _ in 0..<4 where !page.frame.contains(element.frame) {
            page.scroll(byDeltaX: 0, deltaY: page.frame.midY - element.frame.midY)
        }
        XCTAssertTrue(
            page.frame.contains(element.frame) && element.isHittable, "\(element) in sight",
            file: file, line: line)
    }

    /// The text `said`, as its label or value.
    @MainActor
    static func text(_ said: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label == %@ OR value == %@", said, said))
            .firstMatch
    }

    /// A text beginning with `start`, and ending with `end` when given, as
    /// its label or value: for a line whose middle names keys the test
    /// needn't pin.
    @MainActor
    static func text(
        beginning start: String, ending end: String? = nil, in app: XCUIApplication
    )
        -> XCUIElement
    {
        let predicate =
            end.map {
                NSPredicate(
                    format: "(label BEGINSWITH %@ AND label ENDSWITH %@) OR "
                        + "(value BEGINSWITH %@ AND value ENDSWITH %@)",
                    start, $0, start, $0)
            } ?? NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", start, start)
        return app.staticTexts.matching(predicate).firstMatch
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
