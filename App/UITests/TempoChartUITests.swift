import XCTest

/// Progress's best-tempo chart: a song's 5-in-a-row tempo day by day, its
/// cold runs, what's next once it reaches full speed, and choosing the
/// song to chart.
final class TempoChartUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testFiveCleanInARowOnASongChartTheirTempo() throws {
        // Arrange: a session on Song 120 (its tempo known: 120 BPM): the cold
        // run, which isn't one of them, then five clean at full speed
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        let today = Date.now.formatted(.dateTime.month().day())
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.buttons["Song to work on today: none chosen"].click()
        app.sheets.staticTexts["Song 120"].click()
        app.sheets.buttons["Done"].click()
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(app.buttons["Clean"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["100%"].waitForExistence(timeout: 10), "its tempo known")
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
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 10))
        let chart = app.descendants(matching: .any)["Chart: \(title)"]
        XCTAssertTrue(chart.exists)
        XCTAssertTrue(app.descendants(matching: .any)["Clean cold run"].exists, "in the legend")
        XCTAssertTrue(app.staticTexts["Full speed, 5 clean in a row since today."].exists)
        let said = "Last step: on 2 later days, make your cold run (the day's first play)"
        let next = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", said, said))
        XCTAssertTrue(next.firstMatch.exists, said)
        try app.auditAccessibility()
        chart.hover()
        let note =
            "Pointed at \(today): 5 clean runs in a row at 120 BPM; cold run clean at 120 BPM"
        XCTAssertTrue(chart.descendants(matching: .any)[note].waitForExistence(timeout: 5), note)
    }

    @MainActor
    func testAColdRunWithTheGuitarOffIsChartedAndCountsOnlyAfterFullSpeedIsHeld() throws {
        // Arrange: Song 120 at full speed with its guitar part muted: a
        // clean cold run, then five clean
        let app = FixtureLibrary(songs: ["Song 120"]).launch()
        let today = Date.now.formatted(.dateTime.month().day())
        app.startSession(song: "Song 120")
        XCTAssertTrue(app.staticTexts["100%"].waitForExistence(timeout: 10), "its tempo known")
        app.buttons["Show Mixer"].click()
        let mute = app.switches["Mute Guitar & Other"]
        XCTAssertTrue(mute.waitForExistence(timeout: 5))
        mute.click()
        app.buttons["Clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        app.finishSession()
        app.sheets.buttons["Done"].click()

        // Act
        app.outlines["Songs"].staticTexts["Progress"].click()

        // Assert: charted as played with the guitar off, but before the
        // day's five at full speed, so both days of the last step are left
        let title = "Fastest 5 clean runs in a row: Song 120"
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 10))
        let chart = app.descendants(matching: .any)["Chart: \(title)"]
        chart.hover()
        let note =
            "Pointed at \(today): 5 clean runs in a row at 120 BPM; cold run clean at 120 BPM, with the song's guitar off"
        XCTAssertTrue(chart.descendants(matching: .any)[note].waitForExistence(timeout: 5), note)
        let said = "Last step: on 2 later days,"
        let next = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", said, said))
        XCTAssertTrue(next.firstMatch.exists, said)
        XCTAssertFalse(app.buttons["Mark as Able to Play"].exists)
    }

    @MainActor
    func testALoopedSectionHasALineOfItsOwnChosenWithItsSong() throws {
        // Arrange: five clean in a row of Song Parts 120, then five with
        // its chorus looped from the section strip; Progress charts the
        // song
        let app = FixtureLibrary(songs: ["Song Parts 120"]).launch()
        app.startSession("5 min", song: "Song Parts 120")
        XCTAssertTrue(app.buttons["Clean"].waitForExistence(timeout: 10))
        app.buttons["Clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        app.loopSection("Chorus")
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        app.finishSession()
        app.sheets.buttons["Done"].click()
        app.outlines["Songs"].staticTexts["Progress"].click()
        let song = "Fastest 5 clean runs in a row: Song Parts 120"
        XCTAssertTrue(app.staticTexts[song].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Full speed, 5 clean in a row since today."].exists)

        // Act: the chorus, beneath its song in the chooser
        app.buttons["Choose Song or Section…"].click()
        let chorus = app.sheets.staticTexts["Song Parts 120, Chorus"]
        XCTAssertTrue(chorus.waitForExistence(timeout: 5))
        chorus.click()
        app.sheets.buttons["Choose"].click()

        // Assert: its own line, saying it isn't the song's, and the whole
        // song's last step not under it
        let title = "\(song) – Chorus"
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5))
        XCTAssertTrue(
            app.staticTexts[
                "Chorus played on its own. Whether you can play Song Parts 120 goes by runs of the whole song."
            ].exists)
        XCTAssertFalse(app.staticTexts["Full speed, 5 clean in a row since today."].exists)
        try app.auditAccessibility()
    }

    @MainActor
    func testShowWholeSongChartsTheSongASectionIsOf() throws {
        // Arrange: five clean of Song Parts 120, then five over its chorus,
        // charted
        let app = FixtureLibrary(songs: ["Song Parts 120"]).launch()
        app.startSession("5 min", song: "Song Parts 120")
        XCTAssertTrue(app.buttons["Clean"].waitForExistence(timeout: 10))
        app.buttons["Clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        app.loopSection("Chorus")
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        app.finishSession()
        app.sheets.buttons["Done"].click()
        app.outlines["Songs"].staticTexts["Progress"].click()
        let song = "Fastest 5 clean runs in a row: Song Parts 120"
        XCTAssertTrue(app.staticTexts[song].waitForExistence(timeout: 10))
        app.buttons["Choose Song or Section…"].click()
        app.sheets.staticTexts["Song Parts 120, Chorus"].click()
        app.sheets.buttons["Choose"].click()
        XCTAssertTrue(app.staticTexts["\(song) – Chorus"].waitForExistence(timeout: 5))

        // Act
        app.buttons["Show Whole Song"].click()

        // Assert
        XCTAssertTrue(app.staticTexts[song].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Show Whole Song"].exists)
    }

    @MainActor
    func testASectionUnderItsSongsChartChartsItsOwnLine() throws {
        // Arrange: five clean of Song Parts 120, then five over its chorus;
        // Progress charts the song
        let app = FixtureLibrary(songs: ["Song Parts 120"]).launch()
        app.startSession("5 min", song: "Song Parts 120")
        XCTAssertTrue(app.buttons["Clean"].waitForExistence(timeout: 10))
        app.buttons["Clean"].click()
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        app.loopSection("Chorus")
        for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
        app.finishSession()
        app.sheets.buttons["Done"].click()
        app.outlines["Songs"].staticTexts["Progress"].click()
        let song = "Fastest 5 clean runs in a row: Song Parts 120"
        XCTAssertTrue(app.staticTexts[song].waitForExistence(timeout: 10))
        let chorus = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Chart Chorus, held at '"))
        // Under the chart, in a grid built only as it scrolls into sight.
        let page = app.descendants(matching: .any)["Detail"].firstMatch
        for _ in 0..<10 where !chorus.firstMatch.exists {
            page.scroll(byDeltaX: 0, deltaY: -400)
        }
        XCTAssertTrue(chorus.firstMatch.exists, "listed with the tempo it last held")

        // Act
        chorus.firstMatch.click()

        // Assert: its own line
        XCTAssertTrue(app.staticTexts["\(song) – Chorus"].waitForExistence(timeout: 5))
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
            XCTAssertTrue(app.buttons["Clean"].waitForExistence(timeout: 10))
            app.buttons["Clean"].click()
            for _ in 0..<5 { app.typeKey(.return, modifierFlags: []) }
            app.finishSession()
            app.sheets.buttons["Done"].click()
        }
        app.outlines["Songs"].staticTexts["Progress"].click()
        XCTAssertTrue(
            app.staticTexts["Fastest 5 clean runs in a row: Song 120"]
                .waitForExistence(timeout: 10))
        let chooser = app.buttons["Choose Song or Section…"]
        XCTAssertTrue(chooser.exists)
        return (app, chooser)
    }

    @MainActor
    func testTheSongToChartIsFoundBySearching() throws {
        // Arrange
        let (app, chooser) = chartingTwoSongs()

        // Act: search for 9
        chooser.click()
        let search = app.sheets.searchFields["Search songs and sections"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.click()
        search.typeText("9")

        // Assert: only Song 90 is left to choose
        XCTAssertTrue(app.sheets.staticTexts["Song 90"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.sheets.staticTexts["Song 120"].exists)
        try app.auditAccessibility()

        // Act: choose it
        app.sheets.staticTexts["Song 90"].click()
        app.sheets.buttons["Choose"].click()

        // Assert: its line is charted
        XCTAssertTrue(
            app.staticTexts["Fastest 5 clean runs in a row: Song 90"].waitForExistence(timeout: 5)
        )
    }

    @MainActor
    func testFindPutsTheKeysInTheSearch() throws {
        // Arrange: the chooser open, the list holding the keys
        let (app, chooser) = chartingTwoSongs()
        chooser.click()
        let search = app.sheets.searchFields["Search songs and sections"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))

        // Act: Edit › Find…, then 9
        app.typeKey("f", modifierFlags: .command)
        app.typeText("9")

        // Assert: searched, so only Song 90 is listed
        XCTAssertEqual(search.value as? String, "9")
        XCTAssertTrue(app.sheets.staticTexts["Song 90"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.sheets.staticTexts["Song 120"].exists)
    }

    @MainActor
    func testTheSongToChartIsChosenByKeys() throws {
        // Arrange
        let (app, chooser) = chartingTwoSongs()
        chooser.click()
        let search = app.sheets.searchFields["Search songs and sections"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))

        // Act: the next song down, and Return
        app.typeKey(.downArrow, modifierFlags: [])
        app.typeKey(.return, modifierFlags: [])

        // Assert: the list, not the search, had the keys: Song 90 is charted
        XCTAssertTrue(
            app.staticTexts["Fastest 5 clean runs in a row: Song 90"].waitForExistence(timeout: 5)
        )
        XCTAssertFalse(app.sheets.firstMatch.exists)
    }

    @MainActor
    func testTheSongToChartIsChosenByDoubleClick() throws {
        // Arrange
        let (app, chooser) = chartingTwoSongs()
        chooser.click()
        let song = app.sheets.staticTexts["Song 90"]
        XCTAssertTrue(song.waitForExistence(timeout: 5))

        // Act
        song.doubleClick()

        // Assert: charted, and the sheet closed
        XCTAssertTrue(
            app.staticTexts["Fastest 5 clean runs in a row: Song 90"].waitForExistence(timeout: 5)
        )
        XCTAssertFalse(app.sheets.firstMatch.exists)
    }

    @MainActor
    func testASearchMatchingNoSongSaysSo() throws {
        // Arrange
        let (app, chooser) = chartingTwoSongs()
        chooser.click()
        let search = app.sheets.searchFields["Search songs and sections"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))

        // Act
        search.click()
        search.typeText("zz")

        // Assert: said, and nothing to choose
        XCTAssertTrue(app.sheets.staticTexts["Nothing matches “zz”."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.sheets.buttons["Choose"].isEnabled)
        try app.auditAccessibility()
    }
}
