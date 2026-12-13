import XCTest

/// The song's lyrics under the waveform, imported or looked up.
final class LyricsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Opens a tagged song with its lyrics panel showing, as a person who
    /// has (or hasn't) allowed looking lyrics up: allowed, they're looked
    /// up on their own.
    @MainActor
    private func openLyrics(allowingLookup: Bool) -> XCUIApplication {
        var library = FixtureLibrary(songs: ["Song Tagged"])
        library.asksAboutOnlineLookups = true
        library.lookedUpLyrics = "[00:00.00]First line\n[00:30.00]Second line\n"
        let app = library.launch()
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].appears(within: 10))
        if allowingLookup { app.switches["Look up lyrics"].click() }
        app.typeKey(allowingLookup ? .return : .escape, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].disappears(within: 5))
        app.outlines["Songs"].staticTexts["Song Tagged"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.typeKey("l", modifierFlags: [.command, .option])
        let shown =
            allowingLookup ? app.staticTexts["First line"] : app.buttons["Import Lyrics File…"]
        XCTAssertTrue(shown.appears(within: 5))
        return app
    }

    @MainActor
    func testLyricsThatCouldntBeReadArentLookedUpOver() throws {
        // Arrange: a song whose lyrics couldn't be read, its panel open
        var library = FixtureLibrary(
            songs: ["Song Sung Tagged"], lockedFile: "Song Sung Tagged/lyrics.lrc")
        library.lookedUpLyrics = "[00:00.00]First line\n"
        let app = library.launch()
        app.outlines["Songs"].staticTexts["Song Sung Tagged"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.typeKey("l", modifierFlags: [.command, .option])
        XCTAssertTrue(app.buttons["Look Up Lyrics"].appears(within: 5))

        // Act
        app.buttons["Look Up Lyrics"].click()

        // Assert: refused, as it would erase them, said, and not shown
        let refused = "Your change to Song Sung Tagged's lyrics wasn't saved"
        let banner = app.descendants(matching: .any)["Library problem"]
        XCTAssertTrue(
            banner.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", refused, refused)
            ).firstMatch.appears(within: 5))
        XCTAssertFalse(app.staticTexts["First line"].exists)
    }

    /// The sentence saying what Look Up Lyrics sends, shown while looking
    /// lyrics up is off.
    @MainActor
    private func sendsSentence(in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(
            NSPredicate(format: "value BEGINSWITH 'Look Up Lyrics asks lrclib.net'")
        ).firstMatch
    }

    @MainActor
    func testWithLookupsOffLookingUpSaysWhatItSends() throws {
        // Act
        let app = openLyrics(allowingLookup: false)

        // Assert: both offered, what it does said, and the audit passes
        XCTAssertTrue(app.buttons["Look Up Lyrics"].exists)
        XCTAssertTrue(sendsSentence(in: app).exists)
        try app.auditAccessibility()
    }

    @MainActor
    func testLookingUpWithLookupsOffFindsThisSongsLyricsAndLeavesThemOff() throws {
        // Arrange
        let app = openLyrics(allowingLookup: false)

        // Act
        app.buttons["Look Up Lyrics"].click()

        // Assert: the lyrics, and looking up still off, so the sentence
        // returns with the lyrics removed
        XCTAssertTrue(app.staticTexts["First line"].appears(within: 5))
        removeLyrics(in: app)
        XCTAssertTrue(app.buttons["Look Up Lyrics"].appears(within: 5))
        XCTAssertTrue(sendsSentence(in: app).exists)
    }

    @MainActor
    func testWithLookupsOnLyricsComeOnTheirOwnAndShowTheLineBeingSung() throws {
        // Act: open the song's lyrics, looking up allowed
        let app = openLyrics(allowingLookup: true)

        // Assert: looked up without a click; at the start, the first line
        // is the one being sung
        let first = app.staticTexts["First line"]
        XCTAssertTrue(first.appears(within: 5))
        XCTAssertTrue(first.isSelected)
        XCTAssertFalse(app.staticTexts["Second line"].isSelected)
        try app.auditAccessibility()
    }

    /// As a chord sheet writes them, by the shape to play.
    @MainActor
    func testEachLineIsLedByItsChords() throws {
        // Arrange: the lyrics, and the chord lane
        let app = openLyrics(allowingLookup: true)
        app.typeKey("c", modifierFlags: [.command, .control])
        XCTAssertTrue(app.buttons["Find Chords"].appears(within: 5))

        // Act: Am7 from the start, where the first line is sung
        app.typeKey("k", modifierFlags: [.command, .control])
        app.typeText("Am7")
        XCTAssertTrue(
            app.sheets.buttons["Save"].satisfies(
                NSPredicate(format: "isEnabled == true"), within: 10))
        app.typeKey(.return, modifierFlags: [])

        // Assert
        let chords = app.staticTexts.matching(
            NSPredicate(
                format: "label == %@ OR value == %@", "Chords: A minor seven",
                "Chords: A minor seven"))
        XCTAssertTrue(chords.firstMatch.appears(within: 5))
    }

    @MainActor
    func testRemovedLyricsOfferToFindThemAgain() throws {
        // Arrange
        let app = openLyrics(allowingLookup: true)

        // Act
        removeLyrics(in: app)

        // Assert
        XCTAssertTrue(app.buttons["Look Up Lyrics"].appears(within: 5))
        XCTAssertFalse(app.staticTexts["First line"].exists)
    }

    @MainActor
    func testRemovedLyricsArentLookedUpAgainOnTheirOwn() throws {
        // Arrange: looked up on their own, then removed
        let app = openLyrics(allowingLookup: true)
        removeLyrics(in: app)
        XCTAssertTrue(app.buttons["Look Up Lyrics"].appears(within: 5))

        // Act: leave the song, come back and show its lyrics
        app.outlines["Songs"].staticTexts["Today"].click()
        app.outlines["Songs"].staticTexts["Song Tagged"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.typeKey("l", modifierFlags: [.command, .option])

        // Assert: still removed, and not being looked up, which would
        // turn Look Up Lyrics off until the lines came
        let lookUp = app.buttons["Look Up Lyrics"]
        XCTAssertTrue(lookUp.appears(within: 5))
        XCTAssertTrue(lookUp.isEnabled, "not looking them up")
        XCTAssertFalse(app.staticTexts["First line"].exists)
    }

    /// Remove Lyrics, from the lines' menu: the window's, not the File
    /// menu's.
    @MainActor
    private func removeLyrics(in app: XCUIApplication) {
        app.staticTexts["First line"].rightClick()
        app.windows.firstMatch.menuItems["Remove Lyrics"].click()
    }
}
