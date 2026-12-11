import XCTest

/// The song's tab under the waveform.
final class TabUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func openTab(_ song: String = "Song Tabbed") -> XCUIApplication {
        let app = FixtureLibrary(songs: [song]).launch()
        app.outlines["Songs"].staticTexts[song].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.typeKey("t", modifierFlags: [.command, .control])
        return app
    }

    @MainActor
    func testATabFollowsTheSongAndPassesTheAudit() throws {
        // Act
        let app = openTab()

        // Assert: the staff, and a picker for the two parts
        let staff = app.descendants(matching: .any)["Chart: Tab"]
        XCTAssertTrue(staff.waitForExistence(timeout: 5))

        // A moment in (bar 1 starts on the song's first beat), a bar is playing
        staff.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).click()
        XCTAssertTrue(app.descendants(matching: .any)["Bar now"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.radioButtons["Lead"].exists)
        // VoiceOver hears the bars and their notes
        XCTAssertTrue(staff.label.hasPrefix("Tab: Bar 1: E string 1"), staff.label)
        // and the tab's bar length is labeled as that, not as a speed
        XCTAssertTrue(app.radioButtons["Matches Song"].exists)
        try app.auditAccessibility()
    }

    @MainActor
    func testTheSongsChordsAreWrittenOverTheBars() throws {
        // Act: a song whose chords were found, G D C F two seconds each
        let app = openTab("Song Tabbed Chorded")

        // Assert: bar 1 headed by G, bar 2 by D; each is a bar of 120,
        // from the first beat the song's drums are heard on
        let staff = app.descendants(matching: .any)["Chart: Tab"]
        XCTAssertTrue(staff.waitForExistence(timeout: 5))
        let written = NSPredicate(
            format: "label BEGINSWITH 'Tab: Bar 1, G' AND label CONTAINS '; Bar 2, D'")
        let wait = XCTWaiter().wait(
            for: [XCTNSPredicateExpectation(predicate: written, object: staff)], timeout: 10)
        XCTAssertEqual(wait, .completed, staff.label)
        try app.auditAccessibility()
    }

    @MainActor
    func testLoopingBarsSetsTheLoop() throws {
        // Arrange
        let app = openTab()
        XCTAssertTrue(app.buttons["Loop Bars…"].waitForExistence(timeout: 5))

        // Act: bars 1 to 2, the whole four-second song at 120
        app.buttons["Loop Bars…"].click()
        app.typeKey(.return, modifierFlags: [])

        // Assert
        let loop = app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH 'Loop '"))
            .firstMatch
        XCTAssertTrue(loop.waitForExistence(timeout: 5))
    }

    @MainActor
    func testWithKeyMovedTheTabSaysToUseACapo() throws {
        // Arrange
        let app = openTab()
        XCTAssertTrue(app.descendants(matching: .any)["Chart: Tab"].waitForExistence(timeout: 5))

        // Act: the song up 2 frets
        app.buttons["Raise Key"].click()
        app.buttons["Raise Key"].click()

        // Assert: said, with the capo that fits
        let note = app.staticTexts.matching(
            NSPredicate(
                format: "label CONTAINS %@ OR value CONTAINS %@", "capo on fret 2", "capo on fret 2"
            )
        ).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        try app.auditAccessibility()

        // Act: use it
        app.buttons["Use Capo 2"].click()

        // Assert: the tab's frets fit
        XCTAssertTrue(note.waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testASongWithoutATabOffersToImportOne() throws {
        // Act
        let app = openTab("Song A")

        // Assert
        XCTAssertTrue(app.buttons["Import Tab…"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testARemovedTabOffersToImportOneAgain() throws {
        // Arrange
        let app = openTab()
        let tab = app.descendants(matching: .any)["Chart: Tab"]
        XCTAssertTrue(tab.waitForExistence(timeout: 5))

        // Act: Remove Tab, from the tab's menu, not the File menu's
        tab.rightClick()
        app.windows.firstMatch.menuItems["Remove Tab"].click()

        // Assert
        XCTAssertTrue(app.buttons["Import Tab…"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["Chart: Tab"].exists)
    }

    @MainActor
    func testTheFileMenuImportsAndRemovesTheTab() throws {
        // Arrange
        let app = openTab()
        XCTAssertTrue(app.descendants(matching: .any)["Chart: Tab"].waitForExistence(timeout: 5))
        app.menuBars.menuBarItems["File"].click()
        XCTAssertTrue(app.menuItems["Import Tab…"].isEnabled)

        // Act
        app.menuItems["Remove Tab"].click()

        // Assert
        XCTAssertTrue(app.buttons["Import Tab…"].waitForExistence(timeout: 5))
        app.menuBars.menuBarItems["File"].click()
        XCTAssertFalse(app.menuItems["Remove Tab"].isEnabled, "nothing left to remove")
        app.typeKey(.escape, modifierFlags: [])
    }
}
