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

    /// The Add a Person sheet holds still as the role changes, and says
    /// what changing a role keeps only where there is a role to change.
    @MainActor
    func testTheRoleChangesNothingElseInThePersonSheet() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"], people: ["Alex"]).launch()
        XCTAssertTrue(personMenu(in: app).appears(within: 10))
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["People"].appears(within: 10))
        app.toolbars.buttons["People"].click()
        app.buttons["Add Person…"].click()
        let name = app.sheets.textFields.firstMatch
        XCTAssertTrue(name.appears(within: 5))
        let still = name.frame
        let keeps = NSPredicate(
            format: "label CONTAINS %@ OR value CONTAINS %@", "Changing the role",
            "Changing the role")

        // Act: Add, as a teacher
        app.sheets.radioButtons["Teacher"].click()

        // Assert: nothing moved, and no role to change
        XCTAssertEqual(name.frame, still, "the Name field stays where it was")
        XCTAssertFalse(app.sheets.staticTexts.matching(keeps).firstMatch.exists)

        // Act: Edit Alex instead
        app.sheets.buttons["Cancel"].click()
        XCTAssertTrue(app.sheets.firstMatch.disappears(within: 5))
        app.buttons["Edit Alex"].click()

        // Assert: what a new role keeps is said
        XCTAssertTrue(app.sheets.staticTexts.matching(keeps).firstMatch.appears(within: 5))
    }
}
