import XCTest

/// A run for the teacher and its input: one whose input can't start, as
/// when the guitar is unplugged, stays paused, saying why, and what
/// played over it before Play plays on; one moved, or its loop changed,
/// in its count-in is counted in again, recorded on.
final class RunInputUITests: UITestCase {
    /// The text that says `said` in `app`.
    @MainActor
    private func text(_ said: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label == %@ OR value == %@", said, said))
            .firstMatch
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
            "No sound input is connected. Connect your guitar to your Mac, or choose a microphone "
            + "in Sound settings."
        XCTAssertTrue(text(why, in: app).appears(within: 5), why)
        XCTAssertTrue(app.buttons["Play"].exists)
        XCTAssertTrue(bar.buttons["Stop the Click"].exists)
    }

    /// The only check that the player counts a run in again when it is
    /// moved, or its loop changed, in its count-in (`PlayerModel.seek`
    /// calling `SongPlayback.movedCountingIn`, and its `applyLoop`
    /// calling `SongPlayback.loopChangedCountingIn`), whose rules
    /// `SongPlaybackRunTests.movingInTheRunsCountInCountsItInAgainRecorded`
    /// and `changingTheLoopInTheRunsCountInCountsItInAgainRecorded` pin.
    /// Along the way, the run so counted in is kept as it's marked.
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

        // Act: in the two bars counted in, moved on by a click on the
        // waveform, then a loop set from the top to there with ]
        let waveform = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@", "What you hear waveform")
        ).firstMatch
        waveform.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5)).click()
        app.typeKey("]", modifierFlags: [])

        // Assert: counted in again, from the loop's start
        XCTAssertTrue(stopRecording.stays(for: 1), "the run's take not dropped by the new loop")

        // Act: moved in the two bars counted in, before the song comes in
        app.buttons["Back to Loop Start"].click()

        // Assert: counted in again, the run recorded on into the song
        XCTAssertTrue(stopRecording.stays(for: 1), "the run's take not dropped by the move")
        XCTAssertTrue(
            ColdRunUITests.playheadIntoTheSong(in: app).appears(within: 20), "into the song")
        XCTAssertTrue(stopRecording.exists, "the run recorded into the song")

        // Act: the run is marked
        app.typeKey(.return, modifierFlags: [])

        // Assert: its take kept for the report
        let take = app.checkBoxes.matching(NSPredicate(format: "label BEGINSWITH 'Take 1, from '"))
        XCTAssertTrue(take.firstMatch.appears(within: 10), "the run's take kept")
    }
}
