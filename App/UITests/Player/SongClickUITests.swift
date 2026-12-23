import XCTest

/// The song's click in the player's controls and the bar (docs/design.md,
/// *Bottom of every screen*): the beats in a bar and where the accent
/// falls, as the click plays them, and the bar's − and + beside it, the
/// song's Slower and Faster.
final class SongClickUITests: UITestCase {
    @MainActor
    private func bar(_ app: XCUIApplication) -> XCUIElement { app.groups["PlayerBar"] }

    /// The bar's tempo while the click is a song's own, saying `words`.
    @MainActor
    private func songsClick(_ app: XCUIApplication, saying words: String) -> XCUIElement {
        bar(app).buttons.matching(
            NSPredicate(format: "label CONTAINS[c] %@ OR value CONTAINS[c] %@", words, words)
        ).firstMatch
    }

    /// A screen wide enough for the bar to show the click in full.
    private static let wide = "1600x1000"

    /// The accent moved to the last of 4 clicks stays in a bar of 3, on
    /// its first click.
    ///
    /// The only check of the player's Click row (`PlayerControls`): its
    /// Beats in a bar, bound to `PlayerModel.beatsPerBar`, its Move
    /// Accent (`PlayerModel.moveAccent`) and the place it shows;
    /// ClickBarTests.theAccentStaysInAShorterBarAndReturnsWithTheLongerOne
    /// pins the rule.
    @MainActor
    func testTheAccentStaysInTheBarWhenTheBarIsShorter() throws {
        // Arrange: the long song's click on, its accent moved to the last
        // of 4
        let app = FixtureLibrary(songs: ["Song Long"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Song Long"].click()
        let click = app.checkBoxes["Click along with the band"]
        XCTAssertTrue(click.appears(within: 30))
        click.click()
        let moveAccent = app.buttons["Move Accent"]
        XCTAssertTrue(moveAccent.appears(within: 5))
        for _ in 0..<3 { moveAccent.click() }
        XCTAssertTrue(app.staticTexts["Accent on click 4 of 4"].appears(within: 5))

        // Act
        app.radioButtons["3"].click()

        // Assert: on the click the engine accents, the first of 3
        XCTAssertTrue(app.staticTexts["Accent on click 1 of 3"].appears(within: 5))
    }

    /// Under the player's sheets Playback › Move Accent is dimmed, as the
    /// menu's other items for the song behind it are.
    @MainActor
    func testMoveAccentIsDimmedUnderSongTempo() throws {
        // Arrange: the long song's click on
        let app = FixtureLibrary(songs: ["Song Long"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Song Long"].click()
        let click = app.checkBoxes["Click along with the band"]
        XCTAssertTrue(click.appears(within: 30))
        click.click()
        XCTAssertTrue(app.buttons["Move Accent"].appears(within: 5))

        // Act: the menu with the song in front
        let withTheSong = app.enabledItems(in: "Playback", of: ["Move Accent"])

        // Assert: offered
        XCTAssertEqual(withTheSong, ["Move Accent"])

        // Act: the menu with Song Tempo open over the song
        app.typeKey("b", modifierFlags: [.command, .option])
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.appears(within: 10))
        let underTheSheet = app.enabledItems(in: "Playback", of: ["Move Accent"])

        // Assert: dimmed
        XCTAssertEqual(underTheSheet, [])
        sheet.buttons["Not Now"].click()
    }

    @MainActor
    func testPlusOnASongsClickPlaysTheSongFaster() throws {
        // Arrange: the song open, its beats found, its click's tempo shown
        let app = FixtureLibrary(songs: ["Song Long"], screen: Self.wide).launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(
            app.checkBoxes["Click along with the band"].appears(within: 30))
        let tempo = songsClick(app, saying: "Click off: about")
        XCTAssertTrue(tempo.appears(within: 5))
        let before = tempo.label

        // Act: faster
        bar(app).buttons["Faster Song"].click()

        // Assert: faster: the song's speed up, and its click's tempo with it
        let moved = NSPredicate(
            format: "label BEGINSWITH 'Click off: about' AND label != %@", before)
        XCTAssertTrue(bar(app).buttons.matching(moved).firstMatch.appears(within: 5))
        XCTAssertFalse(bar(app).buttons["Click Faster"].exists)

        // Act: slower
        bar(app).buttons["Slower Song"].click()

        // Assert: slower: back to the speed, and the tempo, it had
        XCTAssertTrue(bar(app).buttons[before].appears(within: 5))
    }

    /// − and + beside a song's click are the Playback menu's Slower and
    /// Faster, named Slower Song and Faster Song, which can't go past the
    /// speed's limits.
    ///
    /// The only check that the bar's + is dimmed where the speed can't
    /// go faster (`ClickControls`, through `PlayerModel.canNudgeSpeed`);
    /// SpeedNudgeTests.aPressStopsAtTheSlidersEnds pins the limits.
    @MainActor
    func testAtTheFastestSpeedPlusBesideASongsClickIsDisabled() throws {
        // Arrange: the song open, its beats found, its click's tempo shown
        let app = FixtureLibrary(songs: ["Song Long"], screen: Self.wide).launch()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        XCTAssertTrue(
            app.checkBoxes["Click along with the band"].appears(within: 30))
        XCTAssertTrue(songsClick(app, saying: "Click off: about").appears(within: 5))

        // Act: the menu's Faster to the fastest, 1.25×
        for _ in 0..<6 { app.typeKey("=", modifierFlags: []) }

        // Assert
        let faster = bar(app).buttons["Faster Song"]
        XCTAssertTrue(faster.appears(within: 5))
        XCTAssertFalse(faster.isEnabled)
        XCTAssertTrue(bar(app).buttons["Slower Song"].isEnabled)
    }
}
