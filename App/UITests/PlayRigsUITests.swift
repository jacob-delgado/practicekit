import XCTest

/// Play's rigs are each person's own, and a change is kept as theirs who
/// made it, though someone else is chosen or the window closes before the
/// knob rests.
final class PlayRigsUITests: UITestCase {
    /// Each person plays their own rigs, and a change waiting its half
    /// second as someone else is chosen is kept as theirs who made it.
    @MainActor
    func testPlayShowsTheRigsOfWhoeverIsPracticing() throws {
        // Arrange: Drive on in the first person's rig
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Play"].click()
        let drive = app.checkBoxes["Drive pedal"]
        XCTAssertTrue(drive.appears(within: 5))
        let menu = personMenu(in: app)
        let first = String(menu.label.dropFirst("Who's practicing: ".count))
        drive.click()
        XCTAssertEqual(drive.value as? Int, 1)

        // Act: Sam added, and so practicing, while Play shows
        menu.click()
        app.popovers.buttons["Add a Person…"].click()
        XCTAssertTrue(app.sheets.textFields.firstMatch.appears(within: 10))
        app.sheets.textFields.firstMatch.click()
        app.typeText("Sam")
        app.sheets.buttons["Add"].click()

        // Assert: Sam's own rig, with Drive off
        XCTAssertTrue(drive.satisfies(within: 10) { $0.value as? Int == 0 })

        // Act: the first person chosen again
        menu.click()
        app.popovers.buttons[first].click()
        waitUntil(menu, reads: "Who's practicing: \(first)")

        // Assert: their Drive on, as they left it
        XCTAssertTrue(
            drive.satisfies(within: 10) { $0.value as? Int == 1 }, "\(first)'s change kept")
    }

    /// A rig change is kept though its window closes before the knob
    /// rests: the window's going saves it.
    @MainActor
    func testARigChangeIsKeptThoughItsWindowClosesAtOnce() throws {
        // Arrange: Play in a second window
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        let (front, _) = openSecondWindow(in: app)
        front.outlines["Songs"].staticTexts["Play"].click()
        let drive = front.checkBoxes["Drive pedal"]
        XCTAssertTrue(drive.appears(within: 5))

        // Act: Drive on, and the window closed at once
        drive.click()
        app.typeKey("w", modifierFlags: .command)

        // Assert: Drive on in a window opened after
        XCTAssertTrue(app.windows.element(boundBy: 1).disappears(within: 5), "the window closed")
        let (opened, _) = openSecondWindow(in: app)
        opened.outlines["Songs"].staticTexts["Play"].click()
        XCTAssertTrue(
            opened.checkBoxes["Drive pedal"].satisfies(within: 5) { $0.value as? Int == 1 },
            "the change kept")
    }
}
