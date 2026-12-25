import XCTest

/// A run for the teacher and its input: one whose input can't start, as
/// when the guitar is unplugged, stays paused, saying why, and what
/// played over it before Play plays on; one moved, or its loop changed,
/// in its count-in is counted in again, recorded on; and a Clean in its
/// count-in marks nothing.
final class RunInputUITests: UITestCase {
    /// The text that says `said` in `app`.
    @MainActor
    private func text(_ said: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label == %@ OR value == %@", said, said))
            .firstMatch
    }

    /// Moves the song to `fraction` of its length by a click on its
    /// waveform, which plays the whole song at the first zoom, as a person
    /// moves it. XCTest can't adjust the waveform's slider for VoiceOver,
    /// which says no orientation.
    @MainActor
    private func seek(to fraction: CGFloat, in app: XCUIApplication) {
        app.sliders["Song position"].coordinate(
            withNormalizedOffset: CGVector(dx: fraction, dy: 0.5)
        ).click()
    }

    /// The only check that a run's input failing reaches the song's
    /// click (`songClick.inputFailedToStart()` in `PlayerModel`);
    /// SongClickStateTests.aRunWhoseInputCantStartPlaysTheClickOnAgain
    /// pins the rule.
    @MainActor
    func testARunWhoseInputCantStartLeavesThePausedClickPlayingOn() throws {
        // Arrange: the run for the teacher armed, its input unable to
        // start, and the song's own click played on over it, paused
        var library = FixtureLibrary(
            songs: ["Long Song 120"], heldAtFullSpeed: ("Long Song 120", 120))
        library.inputFailsToStart = true
        let app = library.launch()
        app.startSession(song: "Long Song 120")
        XCTAssertTrue(
            app.checkBoxes["Click along with the band"].appears(within: 30))
        let bar = app.groups["PlayerBar"]
        app.typeKey("k", modifierFlags: .command)
        XCTAssertTrue(bar.buttons["Stop the Click"].appears(within: 5))
        app.checkBoxes["Record this run for your teacher"].click()
        let armed =
            "Press Play: two bars count in, then the song plays from the top as you're recorded."
        XCTAssertTrue(text(armed, in: app).appears(within: 5))

        // Act
        app.typeKey(" ", modifierFlags: [])

        // Assert
        let why =
            "No sound input is connected. Connect your guitar or a microphone to your Mac, then "
            + "choose it in Sound settings."
        XCTAssertTrue(text(why, in: app).appears(within: 5), why)
        XCTAssertTrue(app.buttons["Play"].exists)
        XCTAssertTrue(bar.buttons["Stop the Click"].exists)
    }

    /// The only check that the coach says a clean run counted in again
    /// past the song's first quarter won't count as the whole song
    /// (`PlayerModel.runNotTheWholeSongSaid`, read by `CoachView`), whose
    /// rule
    /// `ColdRunPromptTests.aRunCountedInPastTheFirstQuarterSaysACleanRunWontCount`
    /// pins; moved back to the top in the count-in, it goes.
    @MainActor
    func testARunCountedInPastTheFirstQuarterSaysItWontCount() throws {
        // Arrange: the run for the teacher armed, Play counting it in
        let app = ColdRunUITests.setUpForAColdRunThatCanCount()
        app.checkBoxes["Record this run for your teacher"].click()
        XCTAssertTrue(
            ColdRunUITests.text(ColdRunUITests.armedLine, in: app).appears(within: 5), "armed")
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(app.buttons["Stop Recording"].appears(within: 5), "counted in, recording")

        // Act: moved to the song's middle in the two bars counted in
        seek(to: 0.5, in: app)

        // Assert
        let notWhole = "a clean run won't count as the whole song"
        let wontCount = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", notWhole, notWhole)
        ).firstMatch
        XCTAssertTrue(wontCount.appears(within: 5), "said it won't count")

        // Act: back to the top, in the two bars counted in again
        app.groups["PlayerBar"].buttons["Back to Loop Start"].click()

        // Assert
        XCTAssertTrue(wontCount.disappears(within: 5), "the whole song again")
    }

    /// The only check that a Clean pressed in the run's count-in reaches
    /// no mark (`SessionModel.stepCountIn`, reading the player's
    /// `isCountingIn`), whose rule
    /// `MarkedInACountInTests.aMarkInTheCountInRecordsNothingAndTheRunIsMarkedAfter`
    /// pins: the cold run still awaited and its take recording on, then
    /// marked once the song has come in.
    @MainActor
    func testReturnInTheRunsCountInMarksNothingAndTheTakeRecordsOn() throws {
        // Arrange: the run for the teacher armed, Play counting it in
        let app = ColdRunUITests.setUpForAColdRunThatCanCount()
        app.checkBoxes["Record this run for your teacher"].click()
        XCTAssertTrue(
            ColdRunUITests.text(ColdRunUITests.armedLine, in: app).appears(within: 5), "armed")
        app.typeKey(" ", modifierFlags: [])
        let stopRecording = app.buttons["Stop Recording"]
        XCTAssertTrue(stopRecording.appears(within: 5), "counted in, recording")

        // Act: Return in the two bars counted in
        app.typeKey(.return, modifierFlags: [])

        // Assert: the take records on, the cold run still to play
        XCTAssertTrue(stopRecording.stays(for: 1), "the run's take not ended by the press")
        XCTAssertTrue(
            ColdRunUITests.barStep(saying: "Cold run", in: app).exists, "the cold run unmarked")

        // Act: Return once the song has come in
        XCTAssertTrue(
            ColdRunUITests.playheadIntoTheSong(in: app).appears(within: 15), "into the song")
        app.typeKey(.return, modifierFlags: [])

        // Assert: the cold run marked
        let said = "Cold run: clean at full speed (about 120 BPM), with the song's guitar off"
        XCTAssertTrue(
            ColdRunUITests.text(said, in: app).appears(within: 5), "marked once the song came in")
    }

    /// The only check that the player counts a run in again when it is
    /// moved, or its loop changed, in its count-in (`PlayerModel.seek`
    /// calling `SongPlayback.movedCountingIn`, and its `applyLoop`
    /// calling `SongPlayback.loopChangedCountingIn`), whose rules
    /// `SongPlaybackRunTests.movingInTheRunsCountInCountsItInAgainRecorded`
    /// and `changingTheLoopInTheRunsCountInCountsItInAgainRecorded` pin:
    /// moved to the song's middle, it comes in there, not from the top.
    /// Along the way, the run so counted in is kept as it's marked, from
    /// where the song came in.
    @MainActor
    func testMovingOrLoopingInTheRunsCountInCountsItInAgainStillRecording() throws {
        // Arrange: the run for the teacher armed, Play counting it in
        let app = ColdRunUITests.setUpForAColdRunThatCanCount()
        app.checkBoxes["Record this run for your teacher"].click()
        XCTAssertTrue(
            ColdRunUITests.text(ColdRunUITests.armedLine, in: app).appears(within: 5), "armed")
        app.typeKey(" ", modifierFlags: [])
        let stopRecording = app.buttons["Stop Recording"]
        XCTAssertTrue(stopRecording.appears(within: 5), "counted in, recording")

        // Act: in the two bars counted in, moved near the end, then a loop
        // set from the top to there with ]
        seek(to: 0.9, in: app)
        app.typeKey("]", modifierFlags: [])

        // Assert: counted in again, from the loop's start
        XCTAssertTrue(stopRecording.stays(for: 1), "the run's take not dropped by the new loop")

        // Act: moved to the song's middle, in the loop, in the two bars
        // counted in again
        seek(to: 0.5, in: app)

        // Assert: counted in again, the run recorded on into the song from
        // the middle of the 64-second song, not from the top, which would
        // take half a minute to get there. The clock stands at 0:32 through
        // the count-in, so only a later time says the song came in: a run
        // marked before then keeps no take.
        XCTAssertTrue(stopRecording.stays(for: 1), "the run's take not dropped by the move")
        let pastTheMiddle = "0:3[4-9]"
        let intoTheSong = app.staticTexts.matching(
            NSPredicate(
                format: "label MATCHES %@ OR value MATCHES %@", pastTheMiddle, pastTheMiddle)
        ).firstMatch
        XCTAssertTrue(intoTheSong.appears(within: 15), "into the song from its middle")
        XCTAssertTrue(stopRecording.exists, "the run recorded into the song")

        // Act: the run is marked
        app.typeKey(.return, modifierFlags: [])

        // Assert: its take kept for the report, from where it came in
        let takes = app.checkBoxes.matching(NSPredicate(format: "label BEGINSWITH 'Take '"))
        let take = takes.matching(NSPredicate(format: "label BEGINSWITH 'Take 1, from 0:3'"))
        XCTAssertTrue(
            take.firstMatch.appears(within: 10),
            "the run's take kept, from the middle; takes listed: "
                + "\(takes.allElementsBoundByIndex.map(\.label))")
    }
}
