import XCTest

/// With someone else practicing here too, each screen of a person's own
/// settings says whose they are, and a pedal set up only for someone
/// else says so as it is pressed.
final class WhoseSettingsUITests: UITestCase {
    /// How each screen of a person's settings says another's are changed.
    private static let pedalsAreEach =
        "Everyone chooses what their pedals do. To change someone else's, choose them in File › "
        + "Who's Practicing."

    /// Settings › Pedals and Play's Pedals… name the person whose pedals
    /// they show, and say how to change someone else's.
    @MainActor
    func testThePedalsSayWhoseTheyAre() throws {
        // Arrange: Sam and Ana, Ana practicing
        let app = FixtureLibrary(songs: ["Song A"], people: ["Sam", "Ana"]).launch()
        waitUntil(personMenu(in: app), reads: "Who's practicing: Ana")

        // Act: Settings › Pedals
        app.typeKey(",", modifierFlags: .command)
        let settings = app.windows["com_apple_SwiftUI_Settings_window"]
        XCTAssertTrue(settings.toolbars.buttons["Pedals"].appears(within: 10))
        settings.toolbars.buttons["Pedals"].click()

        // Assert: Ana's, and how to change another's
        XCTAssertTrue(
            Self.text("What each pedal does, for Ana", in: settings).appears(within: 5),
            "Settings says whose")
        XCTAssertTrue(Self.text(Self.pedalsAreEach, in: settings).exists, "and how to change")

        // Act: Play's Pedals…
        settings.buttons[XCUIIdentifierCloseWindow].click()
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.buttons["Pedals…"].appears(within: 5))
        app.buttons["Pedals…"].click()

        // Assert: the sheet says so too
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(
            Self.text("What each pedal does, for Ana", in: sheet).appears(within: 5),
            "Play's sheet says whose")
        XCTAssertTrue(Self.text(Self.pedalsAreEach, in: sheet).exists, "and how to change")
    }

    /// A page turner's key Ana set up does nothing for Sam: pressed with
    /// Sam practicing, the notice says whose it is and where to set up
    /// Sam's, once, however often it is pressed.
    @MainActor
    func testAPedalSetUpForSomeoneElseSaysSoOnce() throws {
        // Arrange: Ana's Page Down is their next step, then Sam chosen
        let app = pageDownSetUpForAnaThenSamChosen()
        let note =
            "Page Down is Ana's pedal, not Sam's. Choose what it does for Sam in "
            + "Settings › Pedals."
        let said = Self.text(note, in: app)

        // Act
        app.typeKey(.pageDown, modifierFlags: [])

        // Assert: said
        XCTAssertTrue(said.appears(within: 5), "says whose pedal it is, and what to do")

        // Act: pressed again
        app.typeKey(.pageDown, modifierFlags: [])

        // Assert: still said once, the notice no longer for being said twice
        XCTAssertTrue(said.stays(for: 2), "said once")
    }

    /// The note of whose pedal a press was is for the person practicing:
    /// choosing someone else takes it back.
    @MainActor
    func testChoosingSomeoneElseTakesBackWhosePedalItWas() throws {
        // Arrange: Sam presses Ana's Page Down
        let app = pageDownSetUpForAnaThenSamChosen()
        let note = app.staticTexts.matching(
            NSPredicate(
                format: "label BEGINSWITH %@ OR value BEGINSWITH %@", "Page Down is",
                "Page Down is")
        ).element(boundBy: 0)
        app.typeKey(.pageDown, modifierFlags: [])
        XCTAssertTrue(note.appears(within: 5), "said for Sam")

        // Act
        personMenu(in: app).click()
        app.popovers.buttons["Ana"].click()

        // Assert
        XCTAssertTrue(note.disappears(within: 5), "taken back for Ana")
    }

    /// The note names whoever set the pedal up by the name they have as
    /// it is pressed: Ana, renamed Bea after Sam was chosen, is Bea.
    @MainActor
    func testWhosePedalItIsNamesThemAsTheyAreNamedNow() throws {
        // Arrange: Ana's Page Down, Sam chosen, then Ana renamed Bea
        let app = pageDownSetUpForAnaThenSamChosen()
        app.typeKey(",", modifierFlags: .command)
        let settings = app.windows["com_apple_SwiftUI_Settings_window"]
        XCTAssertTrue(settings.toolbars.buttons["People"].appears(within: 10))
        settings.toolbars.buttons["People"].click()
        XCTAssertTrue(settings.buttons["Edit Ana"].appears(within: 5))
        settings.buttons["Edit Ana"].click()
        let name = app.sheets.textFields.firstMatch
        XCTAssertTrue(name.appears(within: 5))
        name.click()
        name.typeKey("a", modifierFlags: .command)
        name.typeText("Bea")
        app.sheets.buttons["Save"].click()
        XCTAssertTrue(settings.buttons["Edit Bea"].appears(within: 5), "renamed")
        settings.buttons[XCUIIdentifierCloseWindow].click()
        let note =
            "Page Down is Bea's pedal, not Sam's. Choose what it does for Sam in "
            + "Settings › Pedals."

        // Act
        app.typeKey(.pageDown, modifierFlags: [])

        // Assert
        XCTAssertTrue(Self.text(note, in: app).appears(within: 5), "named as they are now")
    }

    /// The Tuner window says whose guitar input and pitch of A it tunes
    /// with, as someone else is chosen too.
    @MainActor
    func testTheTunerSaysWhoseInputAndPitchItUses() throws {
        // Arrange: Sam and Ana, Ana practicing
        let app = FixtureLibrary(songs: ["Song A"], people: ["Sam", "Ana"]).launch()
        let menu = personMenu(in: app)
        waitUntil(menu, reads: "Who's practicing: Ana")

        // Act: the Tuner
        app.typeKey("t", modifierFlags: [.command, .shift])

        // Assert: Ana's
        let tuner = app.windows["Tuner"]
        XCTAssertTrue(
            Self.text("Using Ana's guitar input and pitch of A.", in: tuner).appears(within: 10),
            "Ana's")

        // Act: Sam chosen
        menu.click()
        app.popovers.buttons["Sam"].click()
        waitUntil(menu, reads: "Who's practicing: Sam")

        // Assert: Sam's
        XCTAssertTrue(
            Self.text("Using Sam's guitar input and pitch of A.", in: tuner).appears(within: 10),
            "Sam's")
    }

    /// The app with Ana's Page Down set up as their next step on Play's
    /// Pedals…, then Sam chosen, for whom it does nothing.
    @MainActor
    private func pageDownSetUpForAnaThenSamChosen() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"], people: ["Sam", "Ana"]).launch()
        let menu = personMenu(in: app)
        waitUntil(menu, reads: "Who's practicing: Ana")
        app.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(app.buttons["Pedals…"].appears(within: 5))
        app.buttons["Pedals…"].click()
        let assign = app.sheets.buttons["Assign a pedal to Next step"]
        XCTAssertTrue(assign.appears(within: 5))
        assign.click()
        XCTAssertTrue(app.sheets.staticTexts["Press the pedal…"].appears(within: 5))
        app.typeKey(.pageDown, modifierFlags: [])
        XCTAssertTrue(app.sheets.staticTexts["Page Down"].appears(within: 5), "Ana's pedal")
        app.sheets.buttons["Done"].click()
        menu.click()
        app.popovers.buttons["Sam"].click()
        waitUntil(menu, reads: "Who's practicing: Sam")
        return app
    }

    /// The text `words` in `element`, read as its label or, as macOS 27.0
    /// reads some, its value.
    @MainActor
    private static func text(_ words: String, in element: XCUIElement) -> XCUIElement {
        // The first bound, not `firstMatch`, which never finds a Settings
        // section's header though the query counts it.
        element.staticTexts.matching(
            NSPredicate(format: "label == %@ OR value == %@", words, words)
        ).element(boundBy: 0)
    }
}
