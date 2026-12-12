import XCTest

/// Two songs, a window each, and one click heard at a time: the own click
/// of the song that came on last, its window's or another's, which every
/// window's bar shows and stops; the Metronome window, a step and a sound
/// answer for the song in the window last in front.
final class TwoWindowClickUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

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
        XCTAssertTrue(songClick(in: long).waitForExistence(timeout: 30))
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(app.windows.element(boundBy: 1).waitForExistence(timeout: 10))
        app.windows.element(boundBy: 0).outlines["Songs"].staticTexts["Song 120"].click()
        let other = window(app, showing: "Song 120")
        XCTAssertTrue(songClick(in: other).waitForExistence(timeout: 30))
        return (long, other)
    }

    /// Brings the window showing `song` in front, as the one in front
    /// covers the other's controls: by ⌘`, which cycles the windows
    /// without a menu (the Window menu's items move as a song plays), and
    /// waits until it is the window in front, which a key then goes to.
    @MainActor
    private func bringToFront(_ window: XCUIElement, showing song: String) {
        let app = XCUIApplication()
        let front = app.windows.element(boundBy: 0)
        let showing = NSPredicate(format: "title BEGINSWITH %@", song)
        for _ in 0..<app.windows.count where !front.title.hasPrefix(song) {
            app.typeKey("`", modifierFlags: .command)
            // Not failing here: with more windows, the next may be another.
            _ = XCTWaiter().wait(
                for: [XCTNSPredicateExpectation(predicate: showing, object: front)], timeout: 2)
        }
        XCTAssertTrue(front.title.hasPrefix(song), "\(song) in front")
    }

    /// Play in a window whose paused click was held for another's: the
    /// song's own click is heard as it plays, and the other's, played on
    /// out of time with it, stops.
    @MainActor
    func testPlayInAWindowHearsItsSongsClickAndStopsTheOthers() throws {
        // Arrange: ⌘K over Song Long, paused, then over Song 120, paused:
        // Song 120's heard, Song Long's held
        let app = FixtureLibrary(songs: ["Song Long", "Song 120"], screen: Self.wide).launch()
        let (long, other) = openTwoSongs(app)
        bringToFront(long, showing: "Song Long")
        app.typeKey("k", modifierFlags: .command)
        XCTAssertTrue(bar(in: long).buttons["Stop the Click"].waitForExistence(timeout: 5))
        bringToFront(other, showing: "Song 120")
        app.typeKey("k", modifierFlags: .command)
        XCTAssertTrue(bar(in: other).buttons["Stop the Click"].waitForExistence(timeout: 5))

        // Act: Play in Song Long's window
        bringToFront(long, showing: "Song Long")
        app.typeKey(" ", modifierFlags: [])

        // Assert: Song 120's waits for its Play; Song Long's is heard
        let start = bar(in: other).buttons["Start the Click"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        XCTAssertEqual(start.value as? String, "Off until Play")
        XCTAssertTrue(bar(in: long).buttons["Stop the Click"].exists)
    }

    /// The bar of a window whose song's own click is held for another's
    /// shows and stops the click heard, leaving its own song's as set.
    @MainActor
    func testStopInTheWindowOfAHeldClickStopsTheClickHeard() throws {
        // Arrange: Song Long playing with its own click, then ⌘K over Song
        // 120, paused: Song 120's heard, Song Long's held
        let app = FixtureLibrary(songs: ["Song Long", "Song 120"], screen: Self.wide).launch()
        let (long, other) = openTwoSongs(app)
        bringToFront(long, showing: "Song Long")
        songClick(in: long).click()
        app.typeKey(" ", modifierFlags: [])
        bringToFront(other, showing: "Song 120")
        app.typeKey("k", modifierFlags: .command)
        XCTAssertTrue(bar(in: other).buttons["Stop the Click"].waitForExistence(timeout: 5))
        bringToFront(long, showing: "Song Long")

        // Act
        bar(in: long).buttons["Stop the Click"].click()

        // Assert: Song 120's stopped; Song Long's own on, heard again
        XCTAssertTrue(bar(in: other).buttons["Start the Click"].waitForExistence(timeout: 5))
        XCTAssertEqual(songClick(in: long).value as? Int, 1)
        XCTAssertTrue(bar(in: long).buttons["Stop the Click"].waitForExistence(timeout: 5))
    }

    /// The Metronome window starts the click of the song in the window
    /// last in front, not the song opened last.
    @MainActor
    func testTheMetronomeWindowStartsTheClickOfTheSongLastInFront() throws {
        // Arrange: Song Long's window in front again, then the Metronome
        // window
        let app = FixtureLibrary(songs: ["Song Long", "Song 120"], screen: Self.wide).launch()
        let (long, other) = openTwoSongs(app)
        bringToFront(long, showing: "Song Long")
        app.typeKey("m", modifierFlags: [.command, .shift])
        let window = app.windows["Metronome"]
        XCTAssertTrue(window.buttons["Start the Click"].waitForExistence(timeout: 5))

        // Act
        window.buttons["Start the Click"].click()

        // Assert: Song Long's own click played on, Song 120's still off
        XCTAssertTrue(bar(in: long).buttons["Stop the Click"].waitForExistence(timeout: 5))
        XCTAssertEqual(songClick(in: long).value as? Int, 1)
        XCTAssertEqual(songClick(in: other).value as? Int, 0)
    }
}
