import XCTest

/// People added in Settings, as an open window's person menu shows them;
/// one added mid-session is
/// `SettingsUITests.testAPersonAddedMidSessionIsAddedButNotChosen`'s.
/// Adding from the person menu, and its sheet's audit, are steps of
/// `WhoIsPracticingUITests.testTheMenuBarChoosesSomeoneAndWaitsForTheirSession`.
/// Every other test that needs people starts with them added
/// (`FixtureLibrary.people`), through the `PeopleModel.add` both call.
final class PeopleUITests: UITestCase {
    /// The person added last practices in the window, as each one added
    /// in Settings is chosen.
    ///
    /// The flow test of adding in Settings (`PeopleSettingsView` calling
    /// `PeopleModel.add`), read in an open window.
    @MainActor
    func testAPersonAddedInSettingsIsInAnOpenWindowsMenu() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(personMenu(in: app).appears(within: 10))
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["People"].appears(within: 10))
        app.toolbars.buttons["People"].click()

        // Act: Alex, then Sam, added in Settings
        for name in ["Alex", "Sam"] {
            app.buttons["Add Person…"].click()
            XCTAssertTrue(app.sheets.textFields.firstMatch.appears(within: 5))
            app.sheets.textFields.firstMatch.click()
            app.typeText(name)
            app.sheets.buttons["Add"].click()
            XCTAssertTrue(app.sheets.firstMatch.disappears(within: 5))
        }
        app.windows["com_apple_SwiftUI_Settings_window"].buttons[XCUIIdentifierCloseWindow].click()

        // Assert: the window's menu has both, Sam practicing
        let menu = personMenu(in: app)
        waitUntil(menu, reads: "Who's practicing: Sam")
        menu.click()
        XCTAssertTrue(app.popovers.buttons["Alex"].appears(within: 5))
    }
}
