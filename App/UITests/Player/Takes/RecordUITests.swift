import XCTest

/// Record where Play first jumps: at the song's end, after a loop's last
/// time, and with Start Loop a Bar Early on. Each take records on through
/// that jump, Play's own (`PlayerModel.play(fromFrame:countingIn:on:)`
/// and `startPlaying`); only a move the person makes ends one
/// (`PlayerModel.seek(toSeconds:)`), as
/// `SongPlaybackTests.aTakeEndsWhereThePersonMovesTheSong` pins, or a
/// change of the Key or the speed.
final class RecordUITests: UITestCase {
    /// Take `number`, kept from `start`, a pattern of the time it began
    /// ("0:0[0-7]"): its label reads "Take 1, from 0:00".
    @MainActor
    private func take(_ number: Int, from start: String, in app: XCUIApplication) -> XCUIElement {
        let label = "Take \(number), from \(start).*"
        return app.checkBoxes.matching(NSPredicate(format: "label MATCHES %@", label)).firstMatch
    }

    /// The play clock reading any of `times`.
    @MainActor
    private func clock(_ times: [String], in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(
            NSPredicate(format: "label IN %@ OR value IN %@", times, times)
        ).firstMatch
    }

    /// Record at the song's end plays it from the top, recorded on; a
    /// click on the waveform, a move the person makes, ends the take.
    @MainActor
    func testRecordAtTheSongsEndRecordsFromTheTopUntilThePersonMovesIt() throws {
        // Arrange: the 64-second song played to its end from near it
        let app = FixtureLibrary(songs: ["Song Long"]).launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 30))
        let waveform = app.sliders["Song position"]
        waveform.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).click()
        app.buttons["Play"].click()
        // The slider reads whole seconds, so the song's end is 64.
        XCTAssertTrue(
            waveform.satisfies(within: 15) { ($0.value as? Double ?? 0) >= 64 }, "at its end")
        XCTAssertTrue(app.buttons["Play"].appears(within: 5), "stopped there by itself")
        let stopRecording = app.buttons["Stop Recording"]

        // Act: Record
        app.typeKey("r", modifierFlags: [])

        // Assert: recorded on from the top, through Play's jump there
        XCTAssertTrue(stopRecording.appears(within: 5), "recording")
        XCTAssertTrue(stopRecording.stays(for: 2), "recorded on through Play's jump")

        // Act: a move the person makes
        waveform.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()

        // Assert: the take ended there, and kept from the top
        XCTAssertTrue(stopRecording.disappears(within: 3), "the take ends at the move")
        XCTAssertTrue(take(1, from: "0:00", in: app).appears(within: 10), "kept from the top")
    }

    /// Record after a loop stopped by itself plays it from its start,
    /// recorded on.
    @MainActor
    func testRecordAfterALoopStoppedRecordsFromItsStart() throws {
        // Arrange: a loop of the song's first five seconds, stopped after
        // three times
        let app = FixtureLibrary(songs: ["Song Long"]).launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 30))
        app.buttons["Play"].click()
        XCTAssertTrue(clock(["0:05", "0:06"], in: app).appears(within: 20), "five seconds in")
        app.typeKey("]", modifierFlags: [])
        XCTAssertTrue(app.radioButtons["3 Times"].appears(within: 5))
        app.radioButtons["3 Times"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 40), "stopped after three times")
        let stopRecording = app.buttons["Stop Recording"]

        // Act: Record, a moment, then Stop Recording
        app.typeKey("r", modifierFlags: [])
        let recording = stopRecording.appears(within: 5)
        let recordedOn = stopRecording.stays(for: 2)
        app.typeKey("r", modifierFlags: [])

        // Assert: recorded on from the loop's start, through Play's jump
        XCTAssertTrue(recording, "recording")
        XCTAssertTrue(recordedOn, "recorded on through Play's jump")
        XCTAssertTrue(take(1, from: "0:00", in: app).appears(within: 10), "kept from its start")
    }

    /// Record with Start Loop a Bar Early on plays from a bar before the
    /// loop, recorded on from there.
    @MainActor
    func testRecordWithTheLeadInOnRecordsFromABarEarly() throws {
        // Arrange: a 64-second song at 40 BPM (a bar is six seconds),
        // looping from 0:08 or 0:09, paused in the loop, with Start Loop a
        // Bar Early on
        let app = FixtureLibrary(songs: ["Song Long 40"]).launch()
        app.outlines["Songs"].staticTexts["Song Long 40"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.buttons["Play"].click()
        XCTAssertTrue(clock(["0:08", "0:09"], in: app).appears(within: 20))
        app.typeKey("[", modifierFlags: [])
        XCTAssertTrue(clock(["0:12", "0:13"], in: app).appears(within: 10))
        app.typeKey("]", modifierFlags: [])
        app.typeKey(" ", modifierFlags: [])
        XCTAssertTrue(app.buttons["Play"].appears(within: 5), "paused in the loop")
        app.menuBars.menuBarItems["Playback"].click()
        app.menuItems["Start Loop a Bar Early"].click()
        let stopRecording = app.buttons["Stop Recording"]

        // Act: Record, a moment, then Stop Recording
        app.typeKey("r", modifierFlags: [])
        let recording = stopRecording.appears(within: 5)
        let recordedOn = stopRecording.stays(for: 2)
        app.typeKey("r", modifierFlags: [])

        // Assert: recorded on from a bar before the loop, whose start is
        // past 0:07, through Play's jump there
        XCTAssertTrue(recording, "recording")
        XCTAssertTrue(recordedOn, "recorded on through Play's jump")
        XCTAssertTrue(
            take(1, from: "0:0[0-7]", in: app).appears(within: 10), "kept from a bar early")
    }

    /// A change of the Key, then the speed, while recording ends each
    /// take there, kept, as a move does: the app's glue
    /// (`PlayerModel.playOtherwise(_:by:)`) into the rule
    /// `SongPlaybackTests.aTakeEndsWhereTheSongPlaysAtAnotherSpeedOrPitch`
    /// pins. Along the way, the first take, held out at the new Key, says
    /// what it plays along at (`TakeNeedsTests`).
    @MainActor
    func testAKeyOrSpeedChangedWhileRecordingEndsTheTakeThere() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song Long"]).launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 30))
        let stopRecording = app.buttons["Stop Recording"]
        let needs =
            "Silent now: it plays along only at full speed and the original Key, as it was "
            + "recorded."
        let said = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", needs, needs)
        ).firstMatch

        // Act: Record, a moment, then Key Up
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(stopRecording.appears(within: 5), "recording")
        XCTAssertTrue(stopRecording.stays(for: 2), "recorded a moment")
        app.typeKey(.upArrow, modifierFlags: .option)

        // Assert: kept, and held out at the new Key, saying why
        XCTAssertTrue(stopRecording.disappears(within: 3), "the take ends at the Key change")
        XCTAssertTrue(take(1, from: "0:0", in: app).appears(within: 10), "the first kept")
        XCTAssertTrue(said.appears(within: 5), "it says what it plays along at")

        // Act: Record again, a moment, then Slower
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(stopRecording.appears(within: 5), "recording again")
        XCTAssertTrue(stopRecording.stays(for: 2), "recorded a moment")
        app.typeKey("-", modifierFlags: [])

        // Assert: kept too
        XCTAssertTrue(stopRecording.disappears(within: 3), "the take ends at the speed change")
        XCTAssertTrue(take(2, from: "0:0", in: app).appears(within: 10), "the second kept")
    }
}
