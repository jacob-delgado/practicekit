import XCTest

/// Each person's preferences, as someone else is chosen: Settings shows
/// theirs, and every screen that reads one follows.
final class PersonPreferencesUITests: UITestCase {
    /// Each person's General settings are their own: Ana's step chime
    /// turned off and their guitar in a stereo pedal leave Sam's as they
    /// were, and come back with them. The pane says whose they are.
    @MainActor
    func testEachPersonsGeneralSettingsAreTheirOwn() throws {
        // Arrange: Ana practicing, an interface with two inputs, General open
        var library = FixtureLibrary(songs: ["Song A"], people: ["Sam", "Ana"])
        library.inputHasTwo = true
        let app = library.launch()
        let menu = personMenu(in: app)
        waitUntil(menu, reads: "Who's practicing: Ana")
        app.typeKey(",", modifierFlags: .command)
        let settings = app.windows["com_apple_SwiftUI_Settings_window"]
        XCTAssertTrue(settings.toolbars.buttons["General"].appears(within: 10))
        settings.toolbars.buttons["General"].click()
        let chime = settings.toggle(named: "Chime when a step's time is up")
        let stereo = settings.radioButtons["Stereo Pedal"]
        let inputOne = settings.radioButtons["Input 1"]
        XCTAssertTrue(Self.text("For Ana", in: settings).appears(within: 5))

        // Act: Ana's chime off, their guitar in a stereo pedal
        chime.click()
        stereo.click()

        // Assert: Ana's changed
        XCTAssertTrue(chime.satisfies(within: 5) { $0.value as? Int == 0 }, "Ana's chime off")
        XCTAssertTrue(stereo.satisfies(within: 5) { $0.value as? Int == 1 }, "Ana's pedal")

        // Act: Sam chosen
        menu.click()
        app.popovers.buttons["Sam"].click()
        waitUntil(menu, reads: "Who's practicing: Sam")

        // Assert: Sam's as they were
        XCTAssertTrue(Self.text("For Sam", in: settings).appears(within: 10), "says whose")
        XCTAssertTrue(chime.satisfies(within: 5) { $0.value as? Int == 1 }, "Sam's chime on")
        XCTAssertTrue(inputOne.satisfies(within: 5) { $0.value as? Int == 1 }, "Sam's input 1")

        // Act: Ana again
        menu.click()
        app.popovers.buttons["Ana"].click()
        waitUntil(menu, reads: "Who's practicing: Ana")

        // Assert: Ana's back
        XCTAssertTrue(Self.text("For Ana", in: settings).appears(within: 10))
        XCTAssertTrue(chime.satisfies(within: 5) { $0.value as? Int == 0 }, "Ana's chime off")
        XCTAssertTrue(stereo.satisfies(within: 5) { $0.value as? Int == 1 }, "Ana's pedal")
    }

    /// The tuner follows the person practicing's pitch of A: Ana's 442
    /// Hz, Sam's 440, and Ana's again as they are chosen again.
    @MainActor
    func testTheTunerTunesToThePitchOfAOfWhoeverPractices() throws {
        // Arrange: Ana practicing, their A raised to 442 Hz, the Tuner open
        let app = FixtureLibrary(songs: ["Song A"], people: ["Sam", "Ana"]).launch()
        let menu = personMenu(in: app)
        waitUntil(menu, reads: "Who's practicing: Ana")
        app.typeKey(",", modifierFlags: .command)
        let settings = app.windows["com_apple_SwiftUI_Settings_window"]
        XCTAssertTrue(settings.toolbars.buttons["Advanced"].appears(within: 10))
        settings.toolbars.buttons["Advanced"].click()
        XCTAssertTrue(settings.buttons["Raise A"].appears(within: 5))
        settings.buttons["Raise A"].click()
        settings.buttons["Raise A"].click()
        settings.buttons[XCUIIdentifierCloseWindow].click()
        app.typeKey("t", modifierFlags: [.command, .shift])
        let tuner = app.windows["Tuner"]
        let at442 = tuner.staticTexts["Tuning to A = 442 Hz, as set in Settings › Advanced"]
        XCTAssertTrue(at442.appears(within: 10), "Ana's A")

        // Act: Sam chosen
        menu.click()
        app.popovers.buttons["Sam"].click()
        waitUntil(menu, reads: "Who's practicing: Sam")

        // Assert: Sam's A, the standard, which the tuner doesn't name
        XCTAssertTrue(at442.disappears(within: 10), "Sam's A")
        XCTAssertTrue(tuner.buttons["Tuning: Standard"].exists, "the tuner still open")

        // Act: Ana again
        menu.click()
        app.popovers.buttons["Ana"].click()
        waitUntil(menu, reads: "Who's practicing: Ana")

        // Assert: Ana's back
        XCTAssertTrue(at442.appears(within: 10), "Ana's A again")
    }

    /// Play's looper is open for whoever left it open: Ana's, opened, is
    /// closed for Sam, and open again for them.
    @MainActor
    func testPlaysLooperIsOpenForWhoeverLeftItOpen() throws {
        // Arrange: Ana practicing, on Play
        let app = FixtureLibrary(songs: ["Song A"], people: ["Sam", "Ana"]).launch()
        let menu = personMenu(in: app)
        waitUntil(menu, reads: "Who's practicing: Ana")
        let play = app.outlines["Songs"].staticTexts["Play"]
        play.click()
        XCTAssertTrue(app.buttons["Turn Amp On"].appears(within: 5))
        let looper = app.scrollViews.containing(.button, identifier: "Turn Amp On").firstMatch
            .disclosureTriangles.firstMatch
        let start = app.buttons["Start Looper"]

        // Act: Ana opens the looper
        app.scrollPlay(toShow: looper)
        looper.click()

        // Assert: open
        XCTAssertTrue(start.appears(within: 5), "Ana's looper open")

        // Act: Sam chosen, on Play
        menu.click()
        app.popovers.buttons["Sam"].click()
        waitUntil(menu, reads: "Who's practicing: Sam")
        play.click()

        // Assert: Sam's closed
        XCTAssertTrue(app.buttons["Turn Amp On"].appears(within: 10))
        XCTAssertFalse(start.exists, "Sam's looper closed")

        // Act: Ana again, on Play
        menu.click()
        app.popovers.buttons["Ana"].click()
        waitUntil(menu, reads: "Who's practicing: Ana")
        play.click()

        // Assert: Ana's open again
        XCTAssertTrue(start.appears(within: 10), "Ana's looper open again")
    }

    /// The text `words` in `window`, read as its label or, as macOS 27.0
    /// reads some, its value.
    @MainActor
    private static func text(_ words: String, in window: XCUIElement) -> XCUIElement {
        // The first bound, not `firstMatch`, which never finds a Settings
        // section's header though the query counts it.
        window.staticTexts.matching(
            NSPredicate(format: "label == %@ OR value == %@", words, words)
        ).element(boundBy: 0)
    }
}
