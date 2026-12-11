import XCTest

final class ReportsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testSharingAReportAsksWhichDaysAndPassesTheAudit() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))

        // Act
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()

        // Assert
        XCTAssertTrue(app.sheets.staticTexts["Share Practice Report"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.sheets.radioButtons["This Week"].exists)
        try app.auditAccessibility()
        app.sheets.buttons["Cancel"].click()
        XCTAssertTrue(app.menuBars.menuBarItems["File"].exists)
    }

    /// Days with no practice make no report, and the sheet says so, where
    /// it used to save an empty one.
    @MainActor
    func testDaysWithNoPracticeMakeNoReport() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))

        // Act
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()

        // Assert
        let note = "No practice or recordings in these days yet, so there's nothing to share."
        XCTAssertTrue(
            app.sheets.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", note, note)
            ).firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.sheets.buttons["Save Report…"].isEnabled)
        XCTAssertFalse(app.sheets.buttons["Share…"].isEnabled)
        app.sheets.buttons["Cancel"].click()
    }

    @MainActor
    func testARecordedTakeCanGoAlongWithTheReport() throws {
        // Arrange: a take of Song A, recorded today
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Record"].waitForExistence(timeout: 10))
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(app.buttons["Stop Recording"].waitForExistence(timeout: 5))
        sleep(2)
        app.typeKey("r", modifierFlags: [])
        XCTAssertTrue(
            app.checkBoxes.matching(NSPredicate(format: "label BEGINSWITH 'Take 1, from '"))
                .firstMatch.waitForExistence(timeout: 5))

        // Act
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()

        // Assert: the take is offered, on, as the person's own choice
        let include = app.sheets.checkBoxes["Include my recordings (1 take)"]
        XCTAssertTrue(include.waitForExistence(timeout: 5))
        XCTAssertEqual(include.value as? Int, 1)
        app.sheets.buttons["Cancel"].click()
    }

    /// A day's notes show what they say, so the person knows which to keep
    /// private without remembering each by date.
    @MainActor
    func testANoteToShareShowsWhatItSays() throws {
        // Arrange: a session today with a note
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        app.chooseSong("Song A")
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        app.finishSession()
        app.sheets.buttons["Add a Note…"].click()
        XCTAssertTrue(app.sheets.textFields.firstMatch.waitForExistence(timeout: 5))
        app.typeText("Chorus change still slow")
        app.sheets.buttons["Done"].click()

        // Act
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()

        // Assert
        XCTAssertTrue(
            app.sheets.checkBoxes.matching(
                NSPredicate(format: "label CONTAINS 'Chorus change still slow'")
            ).firstMatch.waitForExistence(timeout: 5))
        app.sheets.buttons["Cancel"].click()
    }

    @MainActor
    func testAReportCanCoverDaysThePersonChooses() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()
        XCTAssertTrue(app.sheets.radioButtons["Days I Choose"].waitForExistence(timeout: 5))

        // Act
        app.sheets.radioButtons["Days I Choose"].click()

        // Assert: the first and last day to choose
        XCTAssertTrue(app.sheets.datePickers["From"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.sheets.datePickers["To"].exists)
        try app.auditAccessibility()
        app.sheets.buttons["Cancel"].click()
    }

    @MainActor
    func testAReportCanBeSharedThroughTheShareMenu() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10))
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()
        XCTAssertTrue(app.sheets.buttons["Share…"].waitForExistence(timeout: 5))

        // Act
        app.sheets.buttons["Share…"].click()

        // Assert: the system's share menu opens on the report
        let menu = app.menus.firstMatch
        XCTAssertTrue(
            menu.waitForExistence(timeout: 10),
            app.descendants(matching: .any).allElementsBoundByIndex.prefix(40)
                .map { "\($0.elementType.rawValue):\($0.label)" }.joined(separator: "; "))
        // Escape closes the menu, and on some Macs the sheet behind it too
        app.typeKey(.escape, modifierFlags: [])
        if app.sheets.buttons["Cancel"].waitForExistence(timeout: 2) {
            app.sheets.buttons["Cancel"].click()
        }
    }
}
