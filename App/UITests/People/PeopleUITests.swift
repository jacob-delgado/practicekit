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

    /// Removing someone deletes the takes they recorded: once Alex, who
    /// recorded one of Song A, is removed, moving the song to the Trash
    /// names no take. Which takes go, and a deletion cut short going on,
    /// is RemovedPeoplesTakesTests'; Remove listing and deleting them
    /// (`PeopleModel.remove`) is the glue. Along the way, moving the song
    /// to the Trash says Alex's take goes too, as someone else's, and
    /// Remove counts it (`PeopleModel.takesRecorded(by:)`; the count is
    /// RemovedPeoplesTakesTests'), and Song A, open for the first person,
    /// says others' takes show to them (`PlayerModel.loadTakes()`).
    @MainActor
    func testRemovingSomeoneDeletesTheTakesTheyRecorded() throws {
        // Arrange: Alex records a take of Song A
        let app = FixtureLibrary(songs: ["Song A"], people: ["Alex"]).launch()
        let menu = personMenu(in: app)
        waitUntil(menu, reads: "Who's practicing: Alex")
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Record"].appears(within: 10), "Song A opens")
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(app.buttons["Stop Recording"].appears(within: 5), "recording")
        // Recording a moment, so the take holds sound to keep.
        sleep(2)
        app.typeKey("r", modifierFlags: [])
        let take = app.checkBoxes.matching(NSPredicate(format: "label BEGINSWITH 'Take 1, from '"))
        XCTAssertTrue(take.firstMatch.appears(within: 5), "Alex's take is kept")

        // Act: the first person practices
        let first = NSFullUserName().split(separator: " ").first.map(String.init) ?? "Me"
        menu.click()
        app.popovers.buttons[first].click()
        waitUntil(menu, reads: "Who's practicing: \(first)")

        // Assert: Song A says others' takes show to them
        let others =
            "Takes others recorded show when they're practicing, or in a report they share with "
            + "their recordings."
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", others, others)
            ).firstMatch.appears(within: 5), "Song A says Alex's take shows to Alex")

        // Act: Song A's move to the Trash asked
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["Library"].appears(within: 10), "Settings opens")
        let asked = askToMoveSongAToTheTrash(in: app)

        // Assert: it names Alex's take, as someone else's
        XCTAssertTrue(
            asked.contains("a take recorded by someone else who practices here"),
            "moving Song A to the Trash names Alex's take, as someone else's")

        // Act: Alex's removal asked
        app.typeKey(.escape, modifierFlags: [])
        app.toolbars.buttons["People"].click()
        XCTAssertTrue(app.buttons["Remove Alex"].appears(within: 5), "Alex is listed")
        app.buttons["Remove Alex"].click()

        // Assert: it counts Alex's take, gone for good
        let goes = "Alex's practice sessions, goals, journal and one recorded take are deleted"
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", goes, goes)
            ).firstMatch.appears(within: 5), "removing Alex counts their take")

        // Act: Alex removed, and the move asked again
        app.sheets.buttons["Remove Alex"].firstMatch.click()
        XCTAssertTrue(app.buttons["Edit Alex"].disappears(within: 10), "Alex is removed")

        // Assert: no take of Song A is left to name, once the deletion,
        // begun after the removal and away from the main actor, is done
        var askedAgain = askToMoveSongAToTheTrash(in: app)
        let deleted = eventually(within: 10, for: "Alex's take to be deleted") {
            guard askedAgain.contains("recorded") else { return true }
            app.typeKey(.escape, modifierFlags: [])
            XCTAssertTrue(app.buttons["Move to Trash"].disappears(within: 5), "the move is put off")
            askedAgain = askToMoveSongAToTheTrash(in: app)
            return !askedAgain.contains("recorded")
        }
        XCTAssertTrue(deleted, "Alex's take was deleted with Alex")
    }

    /// Asks to move Song A to the Trash from Settings › Library, and
    /// returns what the question says goes with it: its own words, not
    /// the pane's footer, which says recorded takes go too.
    @MainActor
    private func askToMoveSongAToTheTrash(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) -> String {
        app.toolbars.buttons["Library"].click()
        let move = app.buttons["Move Song A to the Trash"]
        XCTAssertTrue(move.appears(within: 10), "Song A is listed", file: file, line: line)
        move.click()
        let goes = "Everything in its folder goes with it"
        let consequence = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", goes, goes)
        ).firstMatch
        XCTAssertTrue(
            consequence.appears(within: 5), "the move is asked, saying what goes", file: file,
            line: line)
        return consequence.label + " " + (consequence.value as? String ?? "")
    }
}
