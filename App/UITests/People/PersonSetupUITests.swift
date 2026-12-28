import XCTest

/// What each person keeps of a song as their own, and what is the song's,
/// the same for everyone: their setup in the player and the click's bar,
/// the rig each section plays and the part of the tab shown. Choosing
/// someone else shows theirs.
final class PersonSetupUITests: UITestCase {
    /// Each person plays a song as they set it up, kept in the journal:
    /// Alex's speed and click aren't Sam's, and come back as Alex left
    /// them once Alex is chosen again, saved as they are by then as Sam is
    /// chosen, within the half second a change waits (#445.29). The
    /// click's bar is the song's, the same for both: a waltz is a waltz
    /// whoever plays it.
    ///
    /// The only check of the player's glue into the journal's setups
    /// (`PlayerModel.readSetup`, `saveNow`, `keepBar`);
    /// `SongSetupTests` pins the journal's rules.
    @MainActor
    func testEachPersonPlaysASongAsTheyLeftItInTheSongsBar() throws {
        // Arrange: Alex slows the song to 90% and turns its click on, in 3
        let app = FixtureLibrary(songs: ["Song Long"], people: ["Sam", "Alex"]).launch()
        let menu = personMenu(in: app)
        waitUntil(menu, reads: "Who's practicing: Alex")
        app.outlines["Songs"].staticTexts["Song Long"].click()
        let speed = app.sliders["Speed"]
        XCTAssertTrue(speed.appears(within: 10), "the song loaded")
        app.typeKey("-", modifierFlags: [])
        app.typeKey("-", modifierFlags: [])
        XCTAssertTrue(Self.speed("90%", in: app).appears(within: 5), "slowed")
        let click = app.checkBoxes["Click along with the band"]
        XCTAssertTrue(click.appears(within: 30), "the song's beats found")
        click.click()
        XCTAssertTrue(app.radioButtons["3"].appears(within: 5), "the click's bar shown")
        app.radioButtons["3"].click()
        let inThree = app.staticTexts["Accent on click 1 of 3"]
        XCTAssertTrue(inThree.appears(within: 5), "Alex plays it in 3")

        // Act: Sam chosen
        menu.click()
        app.popovers.buttons["Sam"].click()

        // Assert: Sam's own, as recorded: full speed, no click
        waitUntil(menu, reads: "Who's practicing: Sam")
        XCTAssertTrue(Self.speed("100%", in: app).appears(within: 10), "Sam's speed his own")
        XCTAssertTrue(click.appears(within: 30), "Sam's song loaded")
        XCTAssertFalse(app.buttons["Move Accent"].exists, "Sam's click off")

        // Act: Sam turns the click on
        click.click()

        // Assert: the song's bar, in 3
        XCTAssertTrue(inThree.appears(within: 5), "the song's bar is the same for Sam")

        // Act: Alex chosen again
        menu.click()
        app.popovers.buttons["Alex"].click()

        // Assert: as Alex left it
        waitUntil(menu, reads: "Who's practicing: Alex")
        XCTAssertTrue(Self.speed("90%", in: app).appears(within: 10), "Alex's speed")
        XCTAssertTrue(inThree.appears(within: 30), "Alex's click on, in 3")
    }

    /// The rig each person gives a song's section is theirs: Alex's Rig B
    /// for Song Parts' chorus isn't Sam's, and is the chorus's again once
    /// Alex is chosen again. `SectionRigTests` pins the journal's rule.
    ///
    /// The only check of the player's glue into the journal's section rigs
    /// (`SectionLane.readRigs`, `setRig(_:of:)`). The rig is chosen with
    /// the song stopped, as `PlayUITests.testASectionWithARigSwitchesTheLiveRig`
    /// says why.
    @MainActor
    func testEachPersonGivesASongsSectionsTheirOwnRigs() throws {
        // Arrange: Alex gives the chorus Rig B, from its menu
        let app = FixtureLibrary(songs: ["Song Parts"], people: ["Sam", "Alex"]).launch()
        let menu = personMenu(in: app)
        waitUntil(menu, reads: "Who's practicing: Alex")
        app.outlines["Songs"].staticTexts["Song Parts"].click()
        let chorus = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chorus, '"))
            .firstMatch
        XCTAssertTrue(chorus.appears(within: 10), "the chorus shown")
        chorus.rightClick()
        // The context menu, not the menu bar's Rig menu with the same items.
        let sectionMenu = app.windows.firstMatch.menus.firstMatch
        sectionMenu.menuItems["Rig"].hover()
        sectionMenu.menuItems["Rig B"].click()
        let onRigB = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Chorus, ' AND label ENDSWITH 'rig B'")
        ).firstMatch
        XCTAssertTrue(onRigB.appears(within: 5), "Alex's chorus on Rig B")

        // Act: Sam chosen
        menu.click()
        app.popovers.buttons["Sam"].click()

        // Assert: Sam's chorus keeps the rig that's on
        waitUntil(menu, reads: "Who's practicing: Sam")
        XCTAssertTrue(chorus.appears(within: 10), "Sam's song shown")
        XCTAssertFalse(onRigB.exists, "Alex's rig isn't Sam's")

        // Act: Alex chosen again
        menu.click()
        app.popovers.buttons["Alex"].click()

        // Assert: the chorus on Alex's Rig B
        waitUntil(menu, reads: "Who's practicing: Alex")
        XCTAssertTrue(onRigB.appears(within: 10), "Alex's rig kept")
    }

    /// The part of a song's tab each person shows is theirs: Alex's Lead
    /// isn't Sam's, who sees the first part, Rhythm, and is Alex's again
    /// once Alex is chosen again. `TabPartTests` pins the journal's rule.
    ///
    /// The only check of the player's glue into the journal's tab part
    /// (`TabLane.read`, `choosePart`).
    @MainActor
    func testEachPersonShowsTheirOwnPartOfASongsTab() throws {
        // Arrange: Alex shows the tab's Lead part
        let app = FixtureLibrary(songs: ["Song Tabbed"], people: ["Sam", "Alex"]).launch()
        let menu = personMenu(in: app)
        waitUntil(menu, reads: "Who's practicing: Alex")
        app.outlines["Songs"].staticTexts["Song Tabbed"].click()
        let (rhythm, lead) = (app.radioButtons["Rhythm"], app.radioButtons["Lead"])
        Self.showTab(in: app)
        XCTAssertTrue(lead.appears(within: 10), "the tab's parts shown")
        lead.click()
        XCTAssertTrue(lead.satisfies(within: 5) { Self.isChosen($0) }, "Alex's Lead chosen")

        // Act: Sam chosen
        menu.click()
        app.popovers.buttons["Sam"].click()

        // Assert: Sam's tab shows its first part
        waitUntil(menu, reads: "Who's practicing: Sam")
        Self.showTab(in: app)
        XCTAssertTrue(rhythm.appears(within: 10), "Sam's tab shown")
        XCTAssertTrue(rhythm.satisfies(within: 5) { Self.isChosen($0) }, "Alex's part isn't Sam's")

        // Act: Alex chosen again
        menu.click()
        app.popovers.buttons["Alex"].click()

        // Assert: Alex's Lead kept
        waitUntil(menu, reads: "Who's practicing: Alex")
        Self.showTab(in: app)
        XCTAssertTrue(lead.appears(within: 10), "Alex's tab shown")
        XCTAssertTrue(lead.satisfies(within: 5) { Self.isChosen($0) }, "Alex's part kept")
    }

    /// Shows the tab of the song the player has loaded, as View › Show Tab
    /// does: a player made for someone chosen starts with it hidden.
    @MainActor
    private static func showTab(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertTrue(
            app.buttons["Play"].appears(within: 10), "the song loaded", file: file, line: line)
        app.typeKey("t", modifierFlags: [.command, .control])
    }

    /// The player's speed shown as `percent`, in the words beside its
    /// slider, as PlayerUITests reads it: the slider's value on macOS
    /// 27.3 doesn't carry the spoken percent.
    @MainActor
    private static func speed(_ percent: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", percent, percent)
        ).firstMatch
    }

    /// Whether a segment of a segmented control is the one chosen: macOS
    /// gives it as the radio button's value, never as selected.
    @MainActor
    private static func isChosen(_ segment: XCUIElement) -> Bool {
        segment.value as? Int == 1
    }
}
