import XCTest

final class SettingsUITests: UITestCase {
    @MainActor
    private func openSettings(
        songs: [String] = ["Song A", "Song B"], people: [String] = []
    ) -> XCUIApplication {
        let app = FixtureLibrary(songs: songs, people: people).launch()
        XCTAssertTrue(app.windows.firstMatch.appears(within: 10))
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["Library"].appears(within: 10))
        return app
    }

    @MainActor
    func testSettingsOpensFromTheFootOfTheSidebar() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.buttons["Settings…"].appears(within: 10))
        let today = XCTAttachment(screenshot: app.windows.firstMatch.screenshot())
        today.name = "today-design"
        today.lifetime = .keepAlways
        add(today)

        // Act
        app.buttons["Settings…"].click()

        // Assert
        XCTAssertTrue(
            app.windows["com_apple_SwiftUI_Settings_window"].appears(within: 10))
    }

    @MainActor
    func testEveryTabKeepsTheWindowTheSameSize() throws {
        // Arrange
        let app = openSettings()
        let window = app.windows["com_apple_SwiftUI_Settings_window"]
        app.toolbars.buttons["General"].click()
        let size = window.frame.size

        for tab in ["Library", "People", "Pedals", "Advanced", "General"] {
            // Act
            app.toolbars.buttons[tab].click()

            // Assert: like System Settings, the window doesn't jump
            XCTAssertEqual(window.frame.size, size, "\(tab) resized the window")
        }
    }

    @MainActor
    func testAssigningAPedalWaitsForItAndCanBeCancelled() throws {
        // Arrange
        let app = openSettings(songs: ["Song A"])
        app.toolbars.buttons["Pedals"].click()
        let assign = app.buttons["Assign a pedal to Play or pause"]
        XCTAssertTrue(assign.appears(within: 5))
        try app.auditAccessibility()

        // Act
        assign.click()
        let waiting = app.staticTexts["Press the pedal…"].appears(within: 5)
        app.buttons["Cancel assigning a pedal to Play or pause"].click()

        // Assert
        XCTAssertTrue(waiting)
        XCTAssertTrue(assign.appears(within: 5))
    }

    @MainActor
    func testEveryTabPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = openSettings()

        // Act & Assert
        app.toolbars.buttons["General"].click()
        try app.auditAccessibility()
        app.toolbars.buttons["Library"].click()
        XCTAssertTrue(app.staticTexts["Space Used"].appears(within: 5))
        try app.auditAccessibility()
        app.toolbars.buttons["People"].click()
        XCTAssertTrue(app.buttons["Add Person…"].appears(within: 5))
        try app.auditAccessibility()
        app.toolbars.buttons["Advanced"].click()
        XCTAssertTrue(app.buttons["Raise A"].appears(within: 5))
        try app.auditAccessibility()
    }

    @MainActor
    func testTheTuningPitchIsSetInAdvancedNotOnTheTuner() throws {
        // Arrange
        let app = openSettings(songs: ["Song A"])

        // Act: Advanced
        app.toolbars.buttons["Advanced"].click()

        // Assert: A = 440 Hz there
        let pitch = app.windows["com_apple_SwiftUI_Settings_window"].staticTexts.matching(
            NSPredicate(format: "label == 'Tuning pitch' AND value == 'A = 440 Hz'"))
        XCTAssertTrue(pitch.firstMatch.appears(within: 5))

        // Act: the tuner
        app.typeKey("t", modifierFlags: [.command, .shift])

        // Assert: no longer set there
        let tuner = app.windows["Tuner"]
        XCTAssertTrue(tuner.buttons["Tuning: Standard"].appears(within: 10))
        XCTAssertFalse(tuner.buttons["Raise A"].exists)
    }

    @MainActor
    func testTheTunerTunesToAPitchOfARaisedInAdvanced() throws {
        // Arrange
        let app = openSettings(songs: ["Song A"])
        app.toolbars.buttons["Advanced"].click()
        XCTAssertTrue(app.buttons["Raise A"].appears(within: 5))

        // Act: raise A to 441 Hz, then open the tuner
        app.buttons["Raise A"].click()
        app.typeKey("t", modifierFlags: [.command, .shift])

        // Assert
        let tuner = app.windows["Tuner"]
        XCTAssertTrue(
            tuner.staticTexts["Tuning to A = 441 Hz, as set in Settings › Advanced"]
                .appears(within: 10))
    }

    /// What nothing takes yet, the mixes of a library never exported, says
    /// so in words, not "Zero kB".
    @MainActor
    func testSpaceNothingTakesYetSaysSo() throws {
        // Arrange
        let app = openSettings()

        // Act
        app.toolbars.buttons["Library"].click()

        // Assert
        XCTAssertTrue(app.staticTexts["None yet"].firstMatch.appears(within: 10))
    }

    @MainActor
    func testDeletingStemsAsksFirstThenTheSongCannotPlay() throws {
        // Arrange
        let app = openSettings()
        app.toolbars.buttons["Library"].click()
        let delete = app.buttons["Delete Separated Tracks of Song B"]
        XCTAssertTrue(delete.appears(within: 10))

        // Act
        delete.click()
        let confirm = app.buttons["Delete Separated Tracks"]
        let asked = confirm.appears(within: 5)
        let trash = "They go to the Trash"
        let saysTrash = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", trash, trash)
        ).firstMatch.exists
        confirm.click()
        Self.closeSettings(in: app)
        app.outlines["Songs"].staticTexts["Song B"].click()

        // Assert
        XCTAssertTrue(asked, "deleting stems asks first")
        XCTAssertTrue(saysTrash, "and says the tracks go to the Trash")
        XCTAssertTrue(app.staticTexts["Can't Play This Song"].appears(within: 10))
    }

    @MainActor
    func testTurningOffTheBreakTakesItOutOfLongSessions() throws {
        // Arrange
        let app = openSettings(songs: ["Song A"])
        app.toolbars.buttons["General"].click()
        let breaks = app.switches.matching(
            NSPredicate(format: "label BEGINSWITH 'Plan a break in long sessions'")
        ).firstMatch
        XCTAssertTrue(breaks.appears(within: 5))

        // Act
        breaks.click()
        Self.closeSettings(in: app)
        app.chooseSong("Song A")
        app.descendants(matching: .any)["45 min"].firstMatch.click()

        // Assert: each tile reads as text, "<step>, <n> minutes, …"
        let tile = { (step: String) in
            app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH %@", "\(step), "))
                .firstMatch
        }
        XCTAssertTrue(tile("Tune").appears(within: 5), "the plan is shown")
        XCTAssertFalse(tile("Break").exists)
    }

    @MainActor
    func testAJournalThatDidNotOpenLeadsFromPeopleToTheLibraryFolder() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.journalWontOpen = true
        let app = library.launch()
        XCTAssertTrue(app.windows.firstMatch.appears(within: 10))
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["People"].appears(within: 10))
        app.toolbars.buttons["People"].click()
        let problem = app.windows["com_apple_SwiftUI_Settings_window"].groups["Library problem"]
        XCTAssertTrue(problem.appears(within: 10))

        // Act
        problem.buttons["Choose Library Folder…"].click()

        // Assert
        XCTAssertTrue(app.buttons["Choose…"].appears(within: 5))
    }

    @MainActor
    func testRemovingAPersonAsksFirst() throws {
        // Arrange
        let app = openSettings(songs: ["Song A"], people: ["Sam"])
        app.toolbars.buttons["People"].click()
        XCTAssertTrue(app.buttons["Remove Sam"].appears(within: 5))

        // Act
        app.buttons["Remove Sam"].click()
        let asked = app.staticTexts["Remove Sam?"].appears(within: 5)
        app.sheets.buttons["Remove Sam"].firstMatch.click()

        // Assert
        XCTAssertTrue(asked, "removing asks first")
        XCTAssertTrue(app.buttons["Edit Sam"].disappears(within: 10))
    }

    /// The only check that removing the person practicing ends a session
    /// open in a window (`PeopleModel.remove` calling
    /// `endSessionsForRemoval`, which reaches `SessionFlow.endForRemoval`),
    /// whose rule
    /// `PersonSwitcherTests.aRemovalEndsEverySessionAndHoldsWhoIsPracticingNoMore`
    /// pins.
    @MainActor
    func testRemovingThePersonPracticingEndsTheirSessionSafely() throws {
        // Arrange: Sam practicing
        let app = FixtureLibrary(songs: ["Song A"], people: ["Sam"]).launch()
        waitUntil(personMenu(in: app), reads: "Who's practicing: Sam")
        app.chooseSong("Song A")
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(
            app.groups["PlayerBar"].buttons["Stop Session"].appears(within: 10))

        // The rig plays through it, so ending it starts free play for Sam
        app.outlines["Songs"].staticTexts["Play"].click()
        app.buttons["Turn Amp On"].click()

        // Act: Sam is removed in Settings mid-session
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["People"].appears(within: 10))
        app.toolbars.buttons["People"].click()
        app.buttons["Remove Sam"].click()
        app.sheets.buttons["Remove Sam"].firstMatch.click()
        Self.closeSettings(in: app)

        // Assert: the session ended with them, the rig stopped as whoever
        // is left took over, recording nothing for the removed person, and
        // the window carries on, free to switch who's practicing again
        XCTAssertTrue(
            app.groups["PlayerBar"].buttons["Start a Session…"].appears(within: 10))
        XCTAssertTrue(app.buttons["Turn Amp On"].appears(within: 5))
        XCTAssertFalse(app.buttons["Count This as Practice"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["Library problem"].exists)
        waitUntil(personMenu(in: app), saysHeld: nil)
    }

    /// The only check of the Add sheet's note while a session is on
    /// (`PeopleModel.addingNote`, shown by Settings' sheet); that Alex
    /// isn't chosen is pinned by
    /// `PersonSwitchTests.aChoiceWhileASessionHoldsWhoIsPracticingIsRefused`.
    /// The note's words are in `PeopleModel`, in the app target, which has
    /// no unit tests; issue #327 moves them into the package to pin them
    /// there.
    @MainActor
    func testAPersonAddedMidSessionIsAddedButNotChosen() throws {
        // Arrange: Sam practicing, mid-session
        let app = FixtureLibrary(songs: ["Song A"], people: ["Sam"]).launch()
        waitUntil(personMenu(in: app), reads: "Who's practicing: Sam")
        app.chooseSong("Song A")
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        XCTAssertTrue(
            app.groups["PlayerBar"].buttons["Stop Session"].appears(within: 10))
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["People"].appears(within: 10))

        // Act: Alex is added in Settings, then the session ends
        app.toolbars.buttons["People"].click()
        app.buttons["Add Person…"].click()
        XCTAssertTrue(app.sheets.textFields.firstMatch.appears(within: 5))
        app.sheets.textFields.firstMatch.click()
        app.typeText("Alex")
        let why = "Sam's session is on, so Alex won't be chosen yet."
        let said = app.sheets.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", why, why)
        ).firstMatch.appears(within: 5)
        app.sheets.buttons["Add"].click()
        Self.closeSettings(in: app)
        app.stopSession()
        app.sheets.buttons["Done"].click()

        // Assert: the sheet said so; Sam practices on, with Alex in the menu
        XCTAssertTrue(said, why)
        let menu = personMenu(in: app)
        waitUntil(menu, saysHeld: nil)
        XCTAssertFalse(app.descendants(matching: .any)["Who's practicing: Alex"].exists)
        XCTAssertEqual(menu.label, "Who's practicing: Sam")
        menu.click()
        XCTAssertTrue(app.popovers.buttons["Alex"].appears(within: 5))
    }

    /// Closes the Settings window with its close button: Command-W could
    /// close the main window if it became key.
    @MainActor
    private static func closeSettings(in app: XCUIApplication) {
        let settings = app.windows["com_apple_SwiftUI_Settings_window"]
        settings.buttons[XCUIIdentifierCloseWindow].click()
    }

    @MainActor
    func testCheckForUpdatesIsInTheAppMenuAndOffWithoutTheSigningKey() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))

        // Act
        let item = app.menuBars.menuItems["Check for Updates…"]

        // Assert: where Mac apps keep it; a test build has no key, so it is off
        XCTAssertTrue(item.exists)
        XCTAssertFalse(item.isEnabled)
    }
}
