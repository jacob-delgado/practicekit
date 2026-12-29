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
            NSPredicate(format: "label == 'Tune to' AND value == 'A = 440 Hz'"))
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
        let putBack =
            "To bring it back, choose it under Trash at the end of the main window's sidebar "
            + "and click Put Back."
        let saysPutBack = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", putBack, putBack)
        ).firstMatch.exists
        delete.click()
        let confirm = app.buttons["Delete Separated Tracks"]
        let asked = confirm.appears(within: 5)
        let trash = "They go to the Trash in Finder"
        let saysTrash = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", trash, trash)
        ).firstMatch.exists
        confirm.click()
        Self.closeSettings(in: app)
        app.outlines["Songs"].staticTexts["Song B"].click()

        // Assert
        XCTAssertTrue(asked, "deleting stems asks first")
        XCTAssertTrue(saysTrash, "and says the tracks go to Finder's Trash")
        XCTAssertTrue(saysPutBack, "the footer says where a song put in the Trash comes back")
        XCTAssertTrue(app.staticTexts["Can't Play “Song B”"].appears(within: 10))
    }

    /// General is the person practicing's: with someone else to choose,
    /// it says whose, and where someone else's are changed.
    @MainActor
    func testGeneralAndAdvancedSayWhoseSettingsTheyAre() throws {
        // Arrange: two people, Sam practicing
        let app = openSettings(songs: ["Song A"], people: ["Sam"])
        // The first bound, not `firstMatch`, which never finds a section's
        // header though the query counts it.
        let says = { (start: String) in
            app.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", start, start)
            ).element(boundBy: 0)
        }
        let everyone =
            "Everyone has their own settings. To change someone else's, choose them in File › "
            + "Who's Practicing."

        // Act: General
        app.toolbars.buttons["General"].click()

        // Assert: whose, and how to change another's
        XCTAssertTrue(says("For Sam").appears(within: 5), "says whose")
        XCTAssertTrue(says(everyone).exists, "and how another's change")
        XCTAssertTrue(says("Online, for Sam").exists, "Online says whose too")

        // Act: Advanced
        app.toolbars.buttons["Advanced"].click()

        // Assert: the pitch of A's, the same way
        XCTAssertTrue(says("Pitch of A, for Sam").appears(within: 5), "says whose")
        XCTAssertTrue(says(everyone).exists, "and how another's change")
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
        remove("Sam", in: app)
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
