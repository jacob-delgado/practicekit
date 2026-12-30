import XCTest

/// Progress's best-tempo chart: a song's 5-in-a-row tempo day by day, its
/// cold runs, what's next once it reaches full speed, and choosing the
/// song to chart.
final class TempoChartUITests: UITestCase {
    @MainActor
    func testFiveCleanInARowOnASongChartTheirTempo() throws {
        // Arrange: a session on Song 120 (its tempo known: 120 BPM): the cold
        // run, which isn't one of them, then five clean at full speed
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        let today = Date.now.formatted(.dateTime.month().day())
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.buttons["Song to work on today: none chosen"].click()
        app.sheets.staticTexts["Song 120"].click()
        app.sheets.buttons["Done"].click()
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "its tempo known")
        app.buttons["Clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        app.finishSession()
        app.sheets.radioButtons["About Right"].click()
        app.sheets.buttons["Done"].click()

        // Act
        app.outlines["Songs"].staticTexts["Progress"].click()

        // Assert: charted at 120 with the clean cold run beside it, named
        // in the legend, full speed reached, and what's next
        let title = "Fastest 5 clean runs in a row: Song 120"
        XCTAssertTrue(app.staticTexts[title].appears(within: 10))
        let chart = app.descendants(matching: .any)["Chart: \(title)"]
        XCTAssertTrue(chart.exists)
        XCTAssertTrue(app.descendants(matching: .any)["Clean cold run"].exists, "in the legend")
        XCTAssertTrue(
            app.staticTexts["First held at full speed today."].exists, "the day it was first held")
        let said =
            "Last step: clean cold runs on 2 different days, each the first time you play it that "
            + "day."
        let next = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", said, said))
        XCTAssertTrue(next.firstMatch.exists, said)
        try app.auditAccessibility()
        chart.hover()
        let note =
            "Pointed at \(today): 5 clean runs in a row at 120 BPM; cold run clean at 120 BPM"
        XCTAssertTrue(chart.descendants(matching: .any)[note].appears(within: 5), note)
    }

    /// Once the song is learned, Progress offers to mark it Able to Play,
    /// which moves it in the sidebar, and is offered no more: the only
    /// check of the line's button (`FullSpeedLine`), whose stage
    /// `FullSpeedStageTests` pins.
    @MainActor
    func testALearnedSongIsMarkedAbleToPlayFromProgress() throws {
        // Arrange: Song 120's last cold run needed played, the summary
        // closed with the song unmarked, then Progress
        let app = FixtureLibrary(
            songs: ["Song 120"], heldAtFullSpeed: ("Song 120", 120), playedAloneYesterday: true
        ).launch()
        app.startSession("5 min", song: "Song 120")
        XCTAssertTrue(app.staticTexts["100%"].appears(within: 10), "the song loaded")
        XCTAssertTrue(app.buttons["Bring the Guitar Back"].appears(within: 5), "set up")
        app.buttons["Clean"].click()
        app.stopSession()
        app.sheets.radioButtons["About Right"].click()
        app.sheets.buttons["Done"].click()
        app.outlines["Songs"].staticTexts["Progress"].click()
        let mark = app.buttons["Mark as Able to Play"]
        XCTAssertTrue(mark.appears(within: 10), "offered once the song is learned")
        let sidebar = app.outlines["Songs"]
        XCTAssertFalse(sidebar.staticTexts["Able to Play"].exists, "no song is Able to Play yet")

        // Act
        mark.click()

        // Assert: moved, and offered no more
        XCTAssertTrue(sidebar.staticTexts["Able to Play"].appears(within: 5), "the song moved")
        XCTAssertTrue(mark.disappears(within: 5), "offered no more")
    }

    @MainActor
    func testALoopedSectionHasALineOfItsOwnChosenWithItsSong() throws {
        // Arrange: five clean in a row of Song Parts 120, then five with
        // its chorus looped from the section strip; Progress charts the
        // song
        let app = FixtureLibrary(songs: ["Song Parts 120"]).launch()
        app.startSession("5 min", song: "Song Parts 120")
        XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
        app.buttons["Clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        app.loopSection("Chorus")
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        app.finishSession()
        app.sheets.buttons["Done"].click()
        app.outlines["Songs"].staticTexts["Progress"].click()
        let song = "Fastest 5 clean runs in a row: Song Parts 120"
        XCTAssertTrue(app.staticTexts[song].appears(within: 10))
        XCTAssertTrue(
            app.staticTexts["First held at full speed today."].exists, "the day it was first held")

        // Act: the chorus, beneath its song in the chooser
        app.buttons["Choose Song or Section…"].click()
        let chorus = app.sheets.staticTexts["Song Parts 120, Chorus"]
        XCTAssertTrue(chorus.appears(within: 5))
        chorus.click()
        app.sheets.buttons["Choose"].click()

        // Assert: its own line, saying it isn't the song's, and the whole
        // song's last step not under it
        let title = "\(song) – Chorus"
        XCTAssertTrue(app.staticTexts[title].appears(within: 5))
        XCTAssertTrue(
            app.staticTexts[
                "Chorus played on its own. Whether you can play Song Parts 120 goes by runs of the whole song."
            ].exists)
        XCTAssertFalse(
            app.staticTexts["First held at full speed today."].exists,
            "the whole song's day, not under the section")
        try app.auditAccessibility()

        // Act: back to the song
        app.buttons["Show Whole Song"].click()

        // Assert: the song charted, with its sections under it, each with
        // the tempo it last held, in a grid built only as it scrolls into
        // sight
        XCTAssertTrue(app.staticTexts[song].appears(within: 5))
        XCTAssertFalse(app.buttons["Show Whole Song"].exists)
        let listed = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Chart Chorus, held at '"))
        let page = app.descendants(matching: .any)["Detail"].firstMatch
        for _ in 0..<10 where !listed.firstMatch.exists {
            page.scroll(byDeltaX: 0, deltaY: -400)
        }
        XCTAssertTrue(listed.firstMatch.exists, "listed with the tempo it last held")

        // Act: the chorus from under the song's chart
        listed.firstMatch.click()

        // Assert: its own line again
        XCTAssertTrue(app.staticTexts[title].appears(within: 5))
        XCTAssertTrue(app.buttons["Show Whole Song"].exists)
    }

    /// Five clean in a row on Song 90, then on Song 120 (each with its
    /// tempo known), then Progress, charting Song 120: its chooser, once it
    /// shows.
    @MainActor
    private func chartingTwoSongs() -> (XCUIApplication, XCUIElement) {
        let app = FixtureLibrary(songs: ["Song 90", "Song 120"]).launch()
        for song in ["Song 90", "Song 120"] {
            app.startSession("5 min", song: song)
            XCTAssertTrue(app.buttons["Clean"].appears(within: 10))
            app.buttons["Clean"].click()
            for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
            app.finishSession()
            app.sheets.buttons["Done"].click()
        }
        app.outlines["Songs"].staticTexts["Progress"].click()
        XCTAssertTrue(
            app.staticTexts["Fastest 5 clean runs in a row: Song 120"]
                .appears(within: 10))
        let chooser = app.buttons["Choose Song or Section…"]
        XCTAssertTrue(chooser.exists)
        return (app, chooser)
    }

    @MainActor
    func testTheSongToChartIsFoundBySearching() throws {
        // Arrange: the chooser open, the list holding the keys
        let (app, chooser) = chartingTwoSongs()
        chooser.click()
        let search = app.sheets.searchFields["Search songs and sections"]
        XCTAssertTrue(search.appears(within: 5))

        // Act: Edit › Find…, then zz
        app.typeKey("f", modifierFlags: .command)
        app.typeText("zz")

        // Assert: searched, and said to match nothing, with nothing to
        // choose
        XCTAssertEqual(search.value as? String, "zz")
        XCTAssertTrue(app.sheets.staticTexts["Nothing matches “zz”."].appears(within: 5))
        XCTAssertFalse(app.sheets.buttons["Choose"].isEnabled)
        try app.auditAccessibility()

        // Act: search for 9 instead
        search.click()
        app.typeKey("a", modifierFlags: .command)
        app.typeText("9")

        // Assert: only Song 90 is left to choose
        XCTAssertEqual(search.value as? String, "9")
        XCTAssertTrue(app.sheets.staticTexts["Song 90"].appears(within: 5))
        XCTAssertFalse(app.sheets.staticTexts["Song 120"].exists)
        try app.auditAccessibility()

        // Act: choose it
        app.sheets.staticTexts["Song 90"].click()
        app.sheets.buttons["Choose"].click()

        // Assert: its line is charted
        XCTAssertTrue(
            app.staticTexts["Fastest 5 clean runs in a row: Song 90"].appears(within: 5)
        )
    }

    /// The chooser's list takes the arrow keys and Return, not its search;
    /// a double-click charts a song too; either closes the sheet.
    @MainActor
    func testTheSongToChartIsChosenByKeysOrADoubleClick() throws {
        // Arrange
        let (app, chooser) = chartingTwoSongs()
        chooser.click()
        let search = app.sheets.searchFields["Search songs and sections"]
        XCTAssertTrue(search.appears(within: 5))

        // Act: the next song down, and Return
        app.typeKey(.downArrow, modifierFlags: [])
        app.typeKey(.return, modifierFlags: [])

        // Assert: the list, not the search, had the keys: Song 90 is charted
        XCTAssertTrue(
            app.staticTexts["Fastest 5 clean runs in a row: Song 90"].appears(within: 5)
        )
        XCTAssertTrue(app.sheets.firstMatch.disappears(within: 5))

        // Act: the chooser again, Song 120 double-clicked
        chooser.click()
        let song = app.sheets.staticTexts["Song 120"]
        XCTAssertTrue(song.appears(within: 5))
        song.doubleClick()

        // Assert: charted, and the sheet closed
        XCTAssertTrue(
            app.staticTexts["Fastest 5 clean runs in a row: Song 120"].appears(within: 5)
        )
        XCTAssertTrue(app.sheets.firstMatch.disappears(within: 5))
    }
}
