import XCTest

/// Song Tempo's click beside the metronome: the song's own click, which
/// the sheet turns on so the tempo chosen is heard against the song, goes
/// on and off through the click hand-off, as the player's switch does,
/// and the sheet gives back what it took over from as it closes.
final class TempoClickUITests: UITestCase {
    /// The bar of the window in front.
    @MainActor
    private func bar(_ app: XCUIApplication) -> XCUIElement { app.groups["PlayerBar"] }

    /// A screen wide enough for the bar to show the click in full.
    private static let wide = "1600x1000"

    /// Song Tempo's Click switch is the player's: turned on beside the
    /// metronome over found beats, the song's own click takes over from
    /// it, as two clicks would fight.
    ///
    /// The only check of the sheet's Click switch
    /// (`TempoSheet.clickIsOn`, through `Click.setSongsClick`);
    /// SongClickTryoutTests.besideTheMetronomeTheSongsClickTakesOverAndClosingPutsTheMetronomeBack
    /// pins the rule.
    @MainActor
    func testSongTemposClickSwitchTakesOverFromTheMetronome() throws {
        // Arrange: Song Long's own click on, then the metronome started
        // away from it, and the song open again beside it, its click held
        let app = FixtureLibrary(songs: ["Song Long"], screen: Self.wide).launch()
        let songs = app.outlines["Songs"]
        songs.staticTexts["Song Long"].click()
        let songClick = app.checkBoxes["Click along with the band"]
        XCTAssertTrue(songClick.appears(within: 30))
        songClick.click()
        songs.staticTexts["Today"].click()
        XCTAssertTrue(bar(app).buttons["Start the Click"].appears(within: 10))
        bar(app).buttons["Start the Click"].click()
        songs.staticTexts["Song Long"].click()
        XCTAssertTrue(songClick.appears(within: 30))
        XCTAssertTrue(bar(app).buttons["Click: 100 BPM"].exists)
        app.typeKey("b", modifierFlags: [.command, .option])
        let sheet = app.sheets.firstMatch
        let click = sheet.checkBoxes["Click"]
        XCTAssertTrue(click.appears(within: 10))

        // Act: off and on again, then close
        click.click()
        click.click()
        app.typeKey(.escape, modifierFlags: [])

        // Assert: the song's own click on for Play, and no metronome
        XCTAssertTrue(sheet.disappears(within: 5))
        XCTAssertTrue(bar(app).buttons["Start the Click"].appears(within: 5))
        XCTAssertFalse(bar(app).buttons["Click: 100 BPM"].exists)
        XCTAssertEqual(songClick.value as? Int, 1)
    }

    /// Song Tempo lends the song's own click to hear the tempo chosen by;
    /// closed with nothing changed, it gives back the metronome it took
    /// over from.
    ///
    /// The only check that the sheet lends the click and gives it back
    /// (`TempoSheet`, calling `Click.tryOutSongsClick` as the song's beats
    /// are there and `Click.endTryout` as it closes);
    /// SongClickTryoutTests.besideTheMetronomeTheSongsClickTakesOverAndClosingPutsTheMetronomeBack
    /// pins the rule.
    @MainActor
    func testSongTempoClosedUnchangedPutsTheMetronomeBack() throws {
        // Arrange: the metronome clicking beside Song Long, its own click
        // off, and Song Tempo open over it
        let app = FixtureLibrary(songs: ["Song Long"], screen: Self.wide).launch()
        XCTAssertTrue(bar(app).buttons["Start the Click"].appears(within: 10))
        bar(app).buttons["Start the Click"].click()
        app.outlines["Songs"].staticTexts["Song Long"].click()
        let songClick = app.checkBoxes["Click along with the band"]
        XCTAssertTrue(songClick.appears(within: 30))
        app.typeKey("b", modifierFlags: [.command, .option])
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.checkBoxes["Click"].appears(within: 10))

        // Act
        app.typeKey(.escape, modifierFlags: [])

        // Assert: the metronome clicking again, the song's own click off
        XCTAssertTrue(sheet.disappears(within: 5))
        XCTAssertTrue(bar(app).buttons["Click: 100 BPM"].appears(within: 5))
        XCTAssertTrue(bar(app).buttons["Stop the Click"].exists)
        XCTAssertEqual(songClick.value as? Int, 0)
    }
}
