import XCTest

/// The song's lyrics under the waveform, imported or looked up.
final class LyricsUITests: UITestCase {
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
            app.sheets.buttons["Save"].satisfies(within: 10) { $0.isEnabled })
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

        // Assert: and Edit › Undo is said to bring them back
        XCTAssertTrue(app.buttons["Look Up Lyrics"].appears(within: 5))
        XCTAssertFalse(app.staticTexts["First line"].exists)
        XCTAssertTrue(undoLine(in: app).appears(within: 5), "Undo said")
    }

    /// The panel's line saying Edit › Undo brings removed lyrics back.
    @MainActor
    private func undoLine(in app: XCUIApplication) -> XCUIElement {
        let said = "Edit › Undo Remove Lyrics (⌘Z) brings them back."
        return app.staticTexts.matching(
            NSPredicate(format: "label == %@ OR value == %@", said, said)
        ).firstMatch
    }

    /// Edit › Undo Remove Lyrics keeps them again, and Redo removes them
    /// again.
    @MainActor
    func testUndoKeepsRemovedLyricsAgainAndRedoRemovesThem() throws {
        // Arrange
        let app = openLyrics(allowingLookup: true)
        removeLyrics(in: app)
        XCTAssertTrue(app.buttons["Look Up Lyrics"].appears(within: 5))

        // Act: Undo
        app.typeKey("z", modifierFlags: .command)

        // Assert: the lines back
        XCTAssertTrue(app.staticTexts["First line"].appears(within: 5), "the lyrics back")

        // Act: Redo
        app.typeKey("z", modifierFlags: [.command, .shift])

        // Assert: removed again
        XCTAssertTrue(app.buttons["Look Up Lyrics"].appears(within: 5), "removed again")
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
        // turn Look Up Lyrics off until the lines came; Undo, gone with
        // the song, isn't said
        let lookUp = app.buttons["Look Up Lyrics"]
        XCTAssertTrue(lookUp.appears(within: 5))
        XCTAssertTrue(lookUp.isEnabled, "not looking them up")
        XCTAssertFalse(app.staticTexts["First line"].exists)
        XCTAssertFalse(undoLine(in: app).exists, "Undo said once it's gone")
    }

    /// Lyrics kept since the song opened without them, by another window,
    /// aren't looked up over as its lyrics show: those kept show.
    @MainActor
    func testLyricsSavedSinceTheSongOpenedArentLookedUpOver() throws {
        // Arrange: the song open, its lyrics hidden, then open in a second
        // window, where its lyrics are looked up on their own and saved
        var library = FixtureLibrary(songs: ["Song Tagged"])
        library.asksAboutOnlineLookups = true
        library.lookedUpLyrics = "[00:00.00]First line\n"
        library.laterLookedUpLyrics = "[00:00.00]Later line\n"
        let app = library.launch()
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].appears(within: 10))
        app.switches["Look up lyrics"].click()
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["Look Things Up Online?"].disappears(within: 5))
        app.outlines["Songs"].staticTexts["Song Tagged"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(app.windows.element(boundBy: 1).appears(within: 10))
        let second = app.windows.element(boundBy: 0)
        second.outlines["Songs"].staticTexts["Song Tagged"].click()
        XCTAssertTrue(second.buttons["Play"].appears(within: 10))
        app.typeKey("l", modifierFlags: [.command, .option])
        XCTAssertTrue(second.staticTexts["First line"].appears(within: 5))
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(app.windows.element(boundBy: 1).disappears(within: 5))

        // Act: the first window shows its lyrics
        app.typeKey("l", modifierFlags: [.command, .option])

        // Assert
        XCTAssertTrue(app.staticTexts["Later line"].staysAway(for: 3), "not looked up over")
        XCTAssertTrue(app.staticTexts["First line"].exists, "those saved show")
    }

    /// Remove Lyrics, from the lines' menu: the window's, not the File
    /// menu's.
    @MainActor
    private func removeLyrics(in app: XCUIApplication) {
        app.staticTexts["First line"].rightClick()
        app.windows.firstMatch.menuItems["Remove Lyrics"].click()
    }
}
