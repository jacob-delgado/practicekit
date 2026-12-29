import XCTest

/// With someone else practicing here too, each screen of a person's own
/// settings says whose they are.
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
