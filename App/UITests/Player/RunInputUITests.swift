import XCTest

/// A run for the teacher whose input can't start, as when the audio
/// interface is unplugged: the song stays paused, saying why, and what
/// played over it before Play plays on.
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
            "No sound input is connected. Plug in your audio interface, or choose an input in "
            + "Sound settings."
        XCTAssertTrue(text(why, in: app).appears(within: 5), why)
        XCTAssertTrue(app.buttons["Play"].exists)
        XCTAssertTrue(bar.buttons["Stop the Click"].exists)
    }
}
