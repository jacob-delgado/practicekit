import XCTest

/// The song's lyrics under the waveform, imported or looked up.
final class LyricsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Opens a tagged song with its lyrics panel showing, as a person who
    /// has (or hasn't) allowed looking lyrics up.
    @MainActor
    private func openLyrics(allowingLookup: Bool) -> XCUIApplication {
        var library = FixtureLibrary(songs: ["Song Tagged"])
        library.asksAboutOnlineLookups = true
        library.lookedUpLyrics = "[00:00.00]First line\n[00:30.00]Second line\n"
        let app = library.launch()
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].waitForExistence(timeout: 10))
        if allowingLookup { app.switches["Look up lyrics"].click() }
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].waitForNonExistence(timeout: 5))
        app.outlines["Songs"].staticTexts["Song Tagged"].click()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 10))
        app.typeKey("l", modifierFlags: [.command, .option])
        XCTAssertTrue(app.buttons["Import Lyrics File…"].waitForExistence(timeout: 5))
        return app
    }

    @MainActor
    func testWithoutLookupsAllowedOnlyImportIsOffered() throws {
        // Act
        let app = openLyrics(allowingLookup: false)

        // Assert: says where to allow it, and passes the audit
        XCTAssertFalse(app.buttons["Look Up in LRCLIB"].exists)
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH 'To look lyrics up'"))
                .firstMatch.exists)
        try app.auditAccessibility()
    }

    @MainActor
    func testLookupsOffLeadToThePersonsSettings() throws {
        // Arrange
        let app = openLyrics(allowingLookup: false)

        // Act
        app.buttons["Open People Settings…"].click()

        // Assert: Settings, on the pane where looking lyrics up is turned on
        XCTAssertTrue(app.windows["People"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testLookedUpLyricsShowTheLineBeingSung() throws {
        // Arrange
        let app = openLyrics(allowingLookup: true)

        // Act
        app.buttons["Look Up in LRCLIB"].click()

        // Assert: at the start, the first line is the one being sung
        let first = app.staticTexts["First line"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue(first.isSelected)
        XCTAssertFalse(app.staticTexts["Second line"].isSelected)
        XCTAssertTrue(app.buttons["Remove Lyrics"].exists)
        try app.auditAccessibility()
    }

    @MainActor
    func testRemovedLyricsOfferToFindThemAgain() throws {
        // Arrange
        let app = openLyrics(allowingLookup: true)
        app.buttons["Look Up in LRCLIB"].click()
        XCTAssertTrue(app.buttons["Remove Lyrics"].waitForExistence(timeout: 5))

        // Act
        app.buttons["Remove Lyrics"].click()

        // Assert
        XCTAssertTrue(app.buttons["Look Up in LRCLIB"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["First line"].exists)
    }
}
