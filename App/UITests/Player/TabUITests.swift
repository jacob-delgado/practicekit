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
        XCTAssertTrue(app.buttons["Remove Tab"].waitForExistence(timeout: 5))

        // Act
        app.buttons["Remove Tab"].click()

        // Assert
        XCTAssertTrue(app.buttons["Import Tab…"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["Chart: Tab"].exists)
    }
}
