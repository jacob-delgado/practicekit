import XCTest

/// Two songs, a window each, and one click heard at a time: the bar of a
/// window whose song's own click is held for another's shows and stops
/// the click heard, and the Metronome window starts the click of the song
/// in the window last in front. A window with no song shows the click
/// beside it, its tempo in the display too. The person's song volume,
/// changed in one window, plays in both.
final class TwoWindowClickUITests: UITestCase {
    /// A screen wide enough for the bar to show the click in full.
    private static let wide = "1600x1000"

    /// The bar of `window`.
    @MainActor
    private func bar(in window: XCUIElement) -> XCUIElement { window.groups["PlayerBar"] }

    /// The song's own click switch in `window`.
    @MainActor
    private func songClick(in window: XCUIElement) -> XCUIElement {
        window.checkBoxes["Click along with the band"]
    }

    /// The window showing `song`, titled for it (with its tempo after it,
    /// once it has one).
    @MainActor
    private func window(_ app: XCUIApplication, showing song: String) -> XCUIElement {
        app.windows.matching(NSPredicate(format: "title BEGINSWITH %@", song)).firstMatch
    }

    /// Song Long open in the first window, then Song 120 in a second, in
    /// front, each with its beats found; gives both windows.
    @MainActor
    private func openTwoSongs(
        _ app: XCUIApplication
    ) -> (long: XCUIElement, other: XCUIElement) {
        app.outlines["Songs"].staticTexts["Song Long"].click()
        let long = window(app, showing: "Song Long")
        XCTAssertTrue(songClick(in: long).appears(within: 30))
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(app.windows.element(boundBy: 1).appears(within: 10))
        app.windows.element(boundBy: 0).outlines["Songs"].staticTexts["Song 120"].click()
        let other = window(app, showing: "Song 120")
        XCTAssertTrue(songClick(in: other).appears(within: 30))
        return (long, other)
    }

    /// Brings the window showing `song` in front, as the one in front
    /// covers the other's controls, and a key then goes to it.
    @MainActor
    private func bringToFront(_ song: String, in app: XCUIApplication) {
        bringForward(in: app) { app.windows.element(boundBy: 0).title.hasPrefix(song) }
    }

    /// The bar of a window whose song's own click is held for another's
    /// shows and stops the click heard, leaving its own song's as set.
    ///
    /// The only check that a window's bar acts on the click heard
    /// (`ClickOwners.songHeard(over:)`, called as `Click` is made);
    /// ClickOwnersTwoWindowsTests.stopInTheWindowOfAHeldClickStopsTheClickHeard
    /// pins the rule.
    @MainActor
    func testStopInTheWindowOfAHeldClickStopsTheClickHeard() throws {
        // Arrange: Song Long playing with its own click, then ⌘K over Song
        // 120, paused: Song 120's heard, Song Long's held
        let app = FixtureLibrary(songs: ["Song Long", "Song 120"], screen: Self.wide).launch()
        let (long, other) = openTwoSongs(app)
        bringToFront("Song Long", in: app)
        songClick(in: long).click()
        app.typeKey(" ", modifierFlags: [])
        bringToFront("Song 120", in: app)
        app.typeKey("k", modifierFlags: .command)
        XCTAssertTrue(bar(in: other).buttons["Stop the Click"].appears(within: 5))
        bringToFront("Song Long", in: app)

        // Act
        bar(in: long).buttons["Stop the Click"].click()

        // Assert: Song 120's stopped and turned off; Song Long's own on,
        // heard again
        XCTAssertTrue(bar(in: other).buttons["Start the Click"].appears(within: 5))
        XCTAssertEqual(songClick(in: other).value as? Int, 0)
        XCTAssertEqual(songClick(in: long).value as? Int, 1)
        XCTAssertTrue(bar(in: long).buttons["Stop the Click"].appears(within: 5))
    }

    /// The Metronome window starts the click of the song in the window
    /// last in front, not the song opened last.
    ///
    /// The only check that a window coming in front shows its song to
    /// the metronome again (`PlayerView`'s `appearsActive`, calling
    /// `MetronomeModel.open`);
    /// SongsBesideTests.aSongShownAgainIsLastAndOpenOnce pins the rule.
    @MainActor
    func testTheMetronomeWindowStartsTheClickOfTheSongLastInFront() throws {
        // Arrange: Song Long's window in front again, then the Metronome
        // window
        let app = FixtureLibrary(songs: ["Song Long", "Song 120"], screen: Self.wide).launch()
        let (long, other) = openTwoSongs(app)
        bringToFront("Song Long", in: app)
        app.typeKey("m", modifierFlags: [.command, .shift])
        let window = app.windows["Metronome"]
        XCTAssertTrue(window.buttons["Start the Click"].appears(within: 5))

        // Act
        window.buttons["Start the Click"].click()

        // Assert: Song Long's own click played on, Song 120's still off
        XCTAssertTrue(bar(in: long).buttons["Stop the Click"].appears(within: 5))
        XCTAssertEqual(songClick(in: long).value as? Int, 1)
        XCTAssertEqual(songClick(in: other).value as? Int, 0)
    }

    /// The song volume is the person's: turned down in one window, the
    /// other window's song plays at it too, as its slider, which shows
    /// what its song plays at, says.
    ///
    /// The only check that a player follows the person's volume as it
    /// changes elsewhere (`PlayerView`'s `FollowsSongVolume`).
    @MainActor
    func testTheSongVolumeTurnedDownInOneWindowPlaysInTheOther() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song Long", "Song 120"], screen: Self.wide).launch()
        let (_, other) = openTwoSongs(app)
        bringToFront("Song Long", in: app)
        let othersVolume = bar(in: other).sliders["Song volume"]
        XCTAssertTrue(othersVolume.appears(within: 5), "Song 120's volume slider")
        let before = othersVolume.normalizedSliderPosition

        // Act: Song Quieter twice in Song Long's window
        app.typeKey(.downArrow, modifierFlags: .command)
        app.typeKey(.downArrow, modifierFlags: .command)

        // Assert
        XCTAssertTrue(
            othersVolume.satisfies(within: 5) {
                abs($0.normalizedSliderPosition - (before - 0.1)) < 0.01
            },
            "Song 120 plays at the volume turned down in Song Long's window")
    }

    /// A window with no song shows, in its display, the tempo of the click
    /// beside it, another window's song's own, as its click does: one
    /// tempo on the bar.
    ///
    /// The only check that the display takes its tempo from the click
    /// the bar holds (`BarDisplay`, making `Click` as `ClickControls`
    /// does); ClickOwnersTwoWindowsTests pins which song that is.
    @MainActor
    func testAWindowWithoutASongShowsTheTempoOfTheClickBesideIt() throws {
        // Arrange: Song Long 120 open, its beats found, then a second
        // window, with no song
        let app = FixtureLibrary(songs: ["Song Long 120"], screen: Self.wide).launch()
        app.outlines["Songs"].staticTexts["Song Long 120"].click()
        XCTAssertTrue(
            songClick(in: window(app, showing: "Song Long 120")).appears(within: 30),
            "the song's beats found")
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(app.windows.element(boundBy: 1).appears(within: 10), "a second window")
        let withoutASong = bar(in: app.windows.element(boundBy: 0))
        let start = withoutASong.buttons["Start the Click"]
        XCTAssertTrue(start.appears(within: 5), "the second window's click")

        // Act
        start.click()

        // Assert: the song's own click heard, its tempo in the display too
        XCTAssertTrue(
            withoutASong.buttons["Click: about 120 BPM"].appears(within: 5),
            "the click beside the window, the song's own")
        let shown = "(?s).*Click at about 120 BPM.*"
        XCTAssertTrue(
            withoutASong.descendants(matching: .any).matching(
                NSPredicate(format: "label MATCHES %@ OR value MATCHES %@", shown, shown)
            ).firstMatch.appears(within: 5),
            "the display shows the tempo of the click beside it")
    }
}
