import XCTest

final class PlayUITests: UITestCase {
    /// Along the way, the window is titled for the page it shows.
    @MainActor
    func testThePedalboardTurnsPedalsOnAndPassesTheAudit() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Play"].click()
        let drive = app.checkBoxes["Drive pedal"]
        XCTAssertTrue(drive.appears(within: 5))

        // Act
        drive.click()

        // Assert
        XCTAssertEqual(drive.value as? Int, 1)
        XCTAssertTrue(app.sliders["Gain"].exists, "each knob is a slider to VoiceOver")
        XCTAssertTrue(app.windows["Play"].exists, "the window titled Play")
        try app.auditAccessibility()
    }

    @MainActor
    func testPlayShowsTheRigsOfWhoeverIsPracticing() throws {
        // Arrange: Drive on in the first person's rig
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Play"].click()
        let drive = app.checkBoxes["Drive pedal"]
        XCTAssertTrue(drive.appears(within: 5))
        drive.click()
        XCTAssertEqual(drive.value as? Int, 1)

        // Act: Sam added, and so practicing, while Play shows
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Who's practicing")).firstMatch
            .click()
        app.popovers.buttons["Add a Person…"].click()
        XCTAssertTrue(app.sheets.textFields.firstMatch.appears(within: 10))
        app.sheets.textFields.firstMatch.click()
        app.typeText("Sam")
        app.sheets.buttons["Add"].click()

        // Assert: Sam's own rig, with Drive off
        XCTAssertTrue(drive.satisfies(within: 10) { $0.value as? Int == 0 })
    }

    /// The rig comes before what to play along with, says what each pedal
    /// does, and its Sliders switch says what it changes.
    @MainActor
    func testTheRigComesFirstAndSaysWhatEachPedalDoes() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))

        // Act
        app.outlines["Songs"].staticTexts["Play"].click()

        // Assert
        let drive = app.checkBoxes["Drive pedal"]
        XCTAssertTrue(drive.appears(within: 5))
        XCTAssertLessThan(drive.frame.minY, app.radioButtons["Groove"].frame.minY)
        let pedals = "Drive adds grit, like an amp turned up loud."
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", pedals, pedals)
            ).firstMatch.exists)
        XCTAssertTrue(app.checkBoxes["Show knobs as sliders"].exists)
    }

    @MainActor
    func testADrumGroovePlaysAlongAndStopsWhenTheChoiceChanges() throws {
        // Arrange: the smallest window, where the controls must still fit
        let app = FixtureLibrary(songs: ["Song A"], screen: "800x600").launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Play"].click()
        let groove = app.radioButtons["Groove"]
        XCTAssertTrue(groove.appears(within: 5))
        app.scrollPlay(toShow: groove)
        groove.click()

        // Act
        app.buttons["Start Groove"].click()

        // Assert: playing, then stopped by choosing something else
        let stop = app.buttons["Stop Groove"]
        XCTAssertTrue(stop.appears(within: 5))
        XCTAssertTrue(app.windows.firstMatch.frame.contains(stop.frame))
        try app.auditAccessibility()
        app.radioButtons["Drone"].click()
        let drone = app.buttons["Start Drone"]
        XCTAssertTrue(drone.appears(within: 5))
        XCTAssertTrue(app.windows.firstMatch.frame.contains(drone.frame))
        try app.auditAccessibility()
    }

    @MainActor
    func testFreePlayIsPlayingUntilCountedAsPractice() throws {
        // Arrange: play for a couple of seconds, in the smallest window
        let app = FixtureLibrary(songs: ["Song A"], screen: "800x600").launch()
        let play = app.outlines["Songs"].staticTexts["Play"]
        XCTAssertTrue(play.appears(within: 10))
        XCTAssertTrue(play.satisfies(within: 5) { $0.isHittable })
        play.click()
        app.buttons["Turn Amp On"].click()
        // Playing a stretch long enough to keep: the journal keeps none
        // shorter than a second, and nothing shows the time going by.
        sleep(2)
        app.buttons["Turn Amp Off"].firstMatch.click()
        let count = app.buttons["Count This as Practice"]
        XCTAssertTrue(count.appears(within: 5))
        // The choice shows where the playing stopped, not past the amp
        XCTAssertTrue(count.isHittable, "the choice is in view without scrolling")

        // Act
        count.click()

        // Assert
        XCTAssertTrue(app.staticTexts["Counted as practice."].appears(within: 5))
        XCTAssertFalse(count.exists)
    }

    @MainActor
    func testPlayingWithTheMicrophoneRefusedSaysHowToAllowIt() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.microphoneRefused = true
        let app = library.launch()
        let play = app.outlines["Songs"].staticTexts["Play"]
        XCTAssertTrue(play.appears(within: 10))
        play.click()

        // Act
        app.buttons["Turn Amp On"].click()

        // Assert: not playing to silence, and the way to allow it
        XCTAssertTrue(app.buttons["Open Privacy Settings"].appears(within: 5))
        XCTAssertFalse(app.buttons["Turn Amp Off"].exists)
    }

    @MainActor
    func testAfterPlayingStartTodaysSessionGoesToToday() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Play"].click()
        app.buttons["Turn Amp On"].click()
        // Playing a stretch long enough to keep: the journal keeps none
        // shorter than a second, and nothing shows the time going by.
        sleep(2)
        app.buttons["Turn Amp Off"].firstMatch.click()
        let start = app.buttons["Start Today's Session"]
        XCTAssertTrue(start.appears(within: 5))

        // Act
        start.click()

        // Assert
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 5))
    }

    @MainActor
    func testTheRigMenuChoosesAndStepsThroughRigs() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.radioButtons["A: Clean"].appears(within: 5))

        // Act: Rig C, then Next Rig twice, wrapping from D to A
        app.typeKey("3", modifierFlags: [.command, .option])
        let chose = app.radioButtons["C: Lead"].value as? Int
        app.typeKey("]", modifierFlags: [.command, .option])
        app.typeKey("]", modifierFlags: [.command, .option])

        // Assert
        XCTAssertEqual(chose, 1)
        XCTAssertEqual(app.radioButtons["A: Clean"].value as? Int, 1)
        XCTAssertTrue(app.menuBars.menuBarItems["Rig"].exists)
    }

    @MainActor
    func testTheRigStaysOnAcrossScreensUntilStoppedFromTheBar() throws {
        // Arrange: the rig on, then another screen
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Play"].click()
        app.buttons["Turn Amp On"].click()
        app.outlines["Songs"].staticTexts["Today"].click()
        let stop = app.groups["PlayerBar"].buttons["Turn Amp Off"]
        XCTAssertTrue(stop.appears(within: 5), "the bar shows the rig is still on")
        XCTAssertTrue(app.groups["PlayerBar"].buttons["Rig A: Clean"].exists)
        app.groups["PlayerBar"].buttons["Next Rig"].click()
        XCTAssertTrue(
            app.groups["PlayerBar"].buttons["Rig B: Crunch"].appears(within: 5),
            "the bar steps to the next rig")
        try app.auditAccessibility()

        // Act
        stop.click()

        // Assert: off, and Play says what was played
        XCTAssertFalse(stop.exists)
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.buttons["Turn Amp On"].appears(within: 5))
    }

    /// The section's rig is chosen with the song stopped in it: while a
    /// song plays, CI's runner spent its main thread drawing the window
    /// and never opened the menu's Rig submenu (2026-12-23). Stop the
    /// Song, not Space: the four-second song had ended before a late ],
    /// and Space played it again.
    @MainActor
    func testASectionWithARigSwitchesTheLiveRig() throws {
        // Arrange: the rig on, and Song A's opening saved as a section,
        // stopped at its start
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Play"].click()
        app.buttons["Turn Amp On"].click()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.buttons["Play"].click()
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label MATCHES '0:0[1-3]' OR value MATCHES '0:0[1-3]'")
            ).firstMatch.appears(within: 5))
        app.typeKey("]", modifierFlags: [])
        app.typeKey("s", modifierFlags: [.command, .option])
        XCTAssertTrue(app.sheets.textFields.firstMatch.appears(within: 5))
        app.sheets.textFields.firstMatch.click()
        app.typeText("Chorus")
        app.sheets.buttons["Save"].click()
        XCTAssertTrue(app.sheets.firstMatch.disappears(within: 5), "the section saved")
        app.buttons["Stop the Song"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10), "stopped in the section")
        let chorus = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chorus, '"))
            .firstMatch
        XCTAssertTrue(chorus.appears(within: 5))

        // Act: give the section Rig B from its menu
        chorus.rightClick()
        // The context menu, not the menu bar's Rig menu with the same items.
        let menu = app.windows.firstMatch.menus.firstMatch
        menu.menuItems["Rig"].hover()
        menu.menuItems["Rig B"].click()

        // Assert: the section says so, and the live rig followed it
        XCTAssertTrue(
            app.buttons.matching(NSPredicate(format: "label ENDSWITH 'rig B'")).firstMatch
                .appears(within: 5))
        XCTAssertTrue(
            app.groups["PlayerBar"].buttons["Rig B: Crunch"].appears(within: 5))
        XCTAssertTrue(app.radioButtons["By Section"].exists)
    }

    @MainActor
    func testPlayingAlongWithASongTurnsItsGuitarPartOffForThatVisit() throws {
        // Arrange: Play, playing along with a song
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.radioButtons["Song"].appears(within: 5))
        app.scrollPlay(toShow: app.radioButtons["Song"])
        app.radioButtons["Song"].click()
        let songs = app.descendants(matching: .any)["Songs to play along with"]
        XCTAssertTrue(songs.appears(within: 5))
        app.scrollPlay(toShow: songs.staticTexts["Song A"])
        songs.staticTexts["Song A"].click()
        try app.auditAccessibility()

        // Act
        app.buttons["Play with the Guitar Part Off"].click()

        // Assert: the song plays with its guitar part off, until brought back
        let off = app.staticTexts.matching(
            NSPredicate(
                format:
                    "label BEGINSWITH 'The guitar part is off' OR value BEGINSWITH 'The guitar part is off'"
            )
        ).firstMatch
        XCTAssertTrue(off.appears(within: 10))
        XCTAssertTrue(app.buttons["Pause"].exists, "it is playing")
        app.buttons["Bring the Guitar Back"].click()
        XCTAssertTrue(off.disappears(within: 5))
    }

    @MainActor
    func testAPageTurnersKeyCanBeAssignedOnPlay() throws {
        // Arrange: Play's pedals, assigning the next step
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.buttons["Pedals…"].appears(within: 5))
        app.buttons["Pedals…"].click()
        XCTAssertTrue(app.sheets.staticTexts["Pedals"].appears(within: 5), "titled, as a sheet is")
        let assign = app.sheets.buttons["Assign a pedal to Next step"]
        XCTAssertTrue(assign.appears(within: 5))
        assign.click()
        XCTAssertTrue(app.sheets.staticTexts["Press the pedal…"].appears(within: 5))

        // Act: the page turner sends Page Down
        app.typeKey(.pageDown, modifierFlags: [])

        // Assert: learned as that key
        XCTAssertTrue(app.sheets.staticTexts["Page Down"].appears(within: 5))
        try app.auditAccessibility()
        app.sheets.buttons["Clear the pedal for Next step"].click()
        app.sheets.buttons["Done"].click()
    }

    @MainActor
    func testAssigningAPedalThatSendsNothingSaysSo() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.buttons["Pedals…"].appears(within: 5))
        app.buttons["Pedals…"].click()
        let assign = app.sheets.buttons["Assign a pedal to Play or pause"]
        XCTAssertTrue(assign.appears(within: 5))

        // Act: Assign…, and no pedal pressed (six seconds under test)
        assign.click()

        // Assert: it stops waiting and says why in the pedal's own row, in
        // sight, not in a footer under every row
        let problem = app.sheets.staticTexts.matching(
            NSPredicate(
                format:
                    "label BEGINSWITH 'Nothing came from a pedal' OR value BEGINSWITH 'Nothing came from a pedal'"
            ))
        XCTAssertTrue(problem.firstMatch.appears(within: 15))
        XCTAssertTrue(problem.firstMatch.isHittable)
        XCTAssertTrue(assign.exists)
        app.sheets.buttons["Done"].click()
    }
}

extension XCUIApplication {
    /// Scrolls Play until `element`, above or below the rig, is in sight,
    /// its middle brought to the page's. The page is found by its Turn Amp
    /// On, so the amp is off as it scrolls. One long scroll to the page's end
    /// left a control where a click straight after could miss it (CI's
    /// "Not hittable: RadioButton 'Song'"), whose place there depends on
    /// the window's height.
    @MainActor
    func scrollPlay(toShow element: XCUIElement) {
        let page = scrollViews.containing(.button, identifier: "Turn Amp On").firstMatch
        XCTAssertTrue(element.appears(within: 5))
        for _ in 0..<4 where !element.isHittable {
            page.scroll(byDeltaX: 0, deltaY: page.frame.midY - element.frame.midY)
        }
        XCTAssertTrue(element.isHittable, "\(element) is in sight on Play")
    }
}
