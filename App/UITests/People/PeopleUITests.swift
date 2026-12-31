import XCTest

/// People added and removed in Settings, as an open window's person menu
/// shows them, one added or removed mid-session among them.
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
    /// TakeRecordTests'), and Song A, open for the first person,
    /// says others' takes show to them (`PlayerModel.loadTakes()`), and
    /// its setup is theirs (`PlayerModel.readWhetherOthersPractice()`). Remove's
    /// steps to keep Alex's takes are followed as far as the report sheet
    /// offering them, so its words stay the app's names and order; Alex,
    /// chosen on the way, is removed while practicing.
    @MainActor
    func testRemovingSomeoneDeletesTheTakesTheyRecorded() throws {
        // Arrange: Alex records a take of Song A
        let app = FixtureLibrary(songs: ["Song A"], people: ["Alex"]).launch()
        let menu = personMenu(in: app)
        waitUntil(menu, reads: "Who's practicing: Alex")
        recordATakeOfSongA(in: app)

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
        XCTAssertTrue(
            setupLine(of: first, in: app).exists, "Song A says its setup is the first person's own")

        // Act: Song A's move to the Trash asked
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["Library"].appears(within: 10), "Settings opens")
        let move = askToMoveSongAToTheTrash(in: app)

        // Assert: it names Alex's take, as someone else's
        XCTAssertTrue(
            move.contains("a take recorded by someone else who practices here"),
            "moving Song A to the Trash names Alex's take, as someone else's")

        // Act: Alex's removal asked
        app.typeKey(.escape, modifierFlags: [])
        let removal = askToRemove("Alex", in: app)

        // Assert: it counts Alex's take, gone for good, and says how to keep it
        let goes =
            "Alex's practice history, goals, setup of each song, settings, rigs, pedals and one "
            + "recorded take are deleted from this Mac, and can't be brought back. To keep Alex's "
            + "recordings, close Settings, then "
            + "choose File › Who's Practicing › Alex and File › Share Practice Report. Select "
            + "“Days I Choose”, set From to any day before Alex started, and click Save Report."
        XCTAssertTrue(removal.contains(goes), "removing Alex counts their take, and how to keep it")

        // Act: its steps, from closing Settings to the report's days
        followTheStepsToKeepTheTakes(of: "Alex", in: app)

        // Assert: From to set, and Alex's take offered to save
        // (From opens six days back, before Alex started today)
        XCTAssertTrue(app.sheets.datePickers["From"].appears(within: 5), "the sheet has From")
        XCTAssertTrue(
            app.sheets.checkBoxes["Include my recordings (1 take)"].appears(within: 5),
            "the report offers Alex's take")
        XCTAssertTrue(app.sheets.buttons["Save Report…"].isEnabled, "Save Report… can be clicked")

        // Act: Alex removed, and the move asked again
        app.sheets.buttons["Cancel"].click()
        XCTAssertTrue(app.sheets.firstMatch.disappears(within: 5), "the report is put off")
        askToRemove("Alex", in: app)
        app.sheets.buttons["Remove Alex"].firstMatch.click()
        XCTAssertTrue(app.buttons["Edit Alex"].disappears(within: 10), "Alex is removed")

        // Assert: no take of Song A is left to name, once the deletion,
        // begun after the removal and away from the main actor, is done
        XCTAssertTrue(songAHasNoTakesLeft(in: app), "Alex's take was deleted with Alex")
    }

    /// The player's line saying whose setup of a song it plays follows the
    /// people as they change, not only as the song opens: someone else
    /// removed in Settings while it shows takes it away.
    ///
    /// The only check of the player hearing of a change of people
    /// (`PeopleModel.peopleChanged`, `PlayerModel.readWhetherOthersPractice()`).
    @MainActor
    func testTheSetupLineGoesWithTheOnlyOtherPerson() throws {
        // Arrange: Song A open for Alex, beside the first person
        let app = FixtureLibrary(songs: ["Song A"], people: ["Alex"]).launch()
        waitUntil(personMenu(in: app), reads: "Who's practicing: Alex")
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(setupLine(of: "Alex", in: app).appears(within: 10), "Song A says it's Alex's")

        // Act: the first person removed in Settings
        let first = NSFullUserName().split(separator: " ").first.map(String.init) ?? "Me"
        askToRemove(first, in: app)
        app.sheets.buttons["Remove \(first)"].firstMatch.click()
        XCTAssertTrue(app.buttons["Edit \(first)"].disappears(within: 10), "\(first) is removed")

        // Assert
        XCTAssertTrue(
            setupLine(of: "Alex", in: app).disappears(within: 5),
            "with nobody else here, Song A no longer says whose it is")
    }

    /// The player's line saying its song's setup is `name`'s.
    @MainActor
    private func setupLine(of name: String, in app: XCUIApplication) -> XCUIElement {
        let setup =
            "This is \(name)'s own setup of the song: mix, speed, the Key you set, the click, "
            + "Match Your Tuner, chord shapes, rigs and tab part. Everyone else who practices "
            + "here keeps their own."
        return app.staticTexts.matching(
            NSPredicate(format: "label == %@ OR value == %@", setup, setup)
        ).firstMatch
    }

    /// Records a take of Song A, to its end, for the one practicing.
    @MainActor
    private func recordATakeOfSongA(
        in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        app.outlines["Songs"].staticTexts["Song A"].click()
        app.recordTheSongToItsEnd(file: file, line: line)
    }

    /// Asks to remove `name` from Settings › People, opening Settings,
    /// and returns what the question says goes with them, said once
    /// their takes are counted.
    @MainActor
    @discardableResult
    private func askToRemove(
        _ name: String, in app: XCUIApplication, file: StaticString = #filePath,
        line: UInt = #line
    ) -> String {
        app.typeKey(",", modifierFlags: .command)
        let people = app.toolbars.buttons["People"]
        XCTAssertTrue(people.appears(within: 10), "Settings opens", file: file, line: line)
        people.click()
        let remove = app.buttons["Remove \(name)"]
        XCTAssertTrue(remove.appears(within: 5), "\(name) is listed", file: file, line: line)
        remove.click()
        let goes = "\(name)'s practice history"
        let consequence = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", goes, goes)
        ).firstMatch
        XCTAssertTrue(
            consequence.appears(within: 5), "the removal is asked, saying what goes", file: file,
            line: line)
        return consequence.label + " " + (consequence.value as? String ?? "")
    }

    /// Follows Remove's steps to keep `name`'s takes, the question
    /// showing, as far as the report's days: puts the removal off,
    /// closes Settings, chooses `name` from File › Who's Practicing,
    /// opens File › Share Practice Report… and selects Days I Choose.
    @MainActor
    private func followTheStepsToKeepTheTakes(
        of name: String, in app: XCUIApplication, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(
            app.sheets.firstMatch.disappears(within: 5), "the removal is put off", file: file,
            line: line)
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(
            app.toolbars.buttons["People"].disappears(within: 5), "Settings closes", file: file,
            line: line)
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Who's Practicing"].hover()
        XCTAssertTrue(
            app.menuItems[name].appears(within: 5), "File › Who's Practicing lists \(name)",
            file: file, line: line)
        app.menuItems[name].click()
        waitUntil(personMenu(in: app), reads: "Who's practicing: \(name)", file: file, line: line)
        app.menuBars.menuBarItems["File"].click()
        let share = app.menuItems["Share Practice Report…"]
        XCTAssertTrue(
            share.isEnabled, "Share Practice Report is there to choose", file: file, line: line)
        share.click()
        let days = app.sheets.radioButtons["Days I Choose"]
        XCTAssertTrue(
            days.appears(within: 5), "the sheet offers Days I Choose", file: file, line: line)
        days.click()
    }

    /// Whether moving Song A to the Trash, asked again until the deletion
    /// of a removed person's takes is done, names no take: it's begun
    /// after the removal, away from the main actor.
    @MainActor
    private func songAHasNoTakesLeft(in app: XCUIApplication) -> Bool {
        var asked = askToMoveSongAToTheTrash(in: app)
        return eventually(within: 10, for: "the removed person's take to be deleted") {
            guard asked.contains("recorded") else { return true }
            app.typeKey(.escape, modifierFlags: [])
            XCTAssertTrue(app.buttons["Move to Trash"].disappears(within: 5), "the move is put off")
            asked = askToMoveSongAToTheTrash(in: app)
            return !asked.contains("recorded")
        }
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
        let goes = "Its tracks"
        let consequence = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", goes, goes)
        ).firstMatch
        XCTAssertTrue(
            consequence.appears(within: 5), "the move is asked, saying what goes", file: file,
            line: line)
        return consequence.label + " " + (consequence.value as? String ?? "")
    }
}

/// Removing someone in Settings, and adding someone while a session is
/// on.
extension PeopleUITests {
    @MainActor
    func testRemovingAPersonAsksFirst() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"], people: ["Sam"]).launch()
        XCTAssertTrue(app.windows.firstMatch.appears(within: 10))
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.toolbars.buttons["People"].appears(within: 10))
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
        closeSettings(in: app)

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
        closeSettings(in: app)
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
}
