import XCTest

/// The song's tab under the waveform.
final class TabUITests: UITestCase {
    @MainActor
    private func openTab(_ song: String = "Song Tabbed") -> XCUIApplication {
        let app = FixtureLibrary(songs: [song]).launch()
        app.outlines["Songs"].staticTexts[song].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.typeKey("t", modifierFlags: [.command, .control])
        return app
    }

    @MainActor
    func testATabFollowsTheSongAndPassesTheAudit() throws {
        // Act
        let app = openTab()

        // Assert: the staff, and a picker for the two parts
        let staff = app.descendants(matching: .any)["Chart: Tab"]
        XCTAssertTrue(staff.appears(within: 5))

        // A moment in (bar 1 starts on the song's first beat), a bar is playing
        staff.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).click()
        XCTAssertTrue(app.descendants(matching: .any)["Bar now"].appears(within: 5))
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
        XCTAssertTrue(staff.appears(within: 5))
        XCTAssertTrue(
            staff.satisfies(within: 10) {
                $0.label.hasPrefix("Tab: Bar 1, G") && $0.label.contains("; Bar 2, D")
            }, staff.label)
        try app.auditAccessibility()
    }

    @MainActor
    func testLoopingBarsSetsTheLoop() throws {
        // Arrange
        let app = openTab()
        XCTAssertTrue(app.buttons["Loop Bars…"].appears(within: 5))

        // Act: bars 1 to 2, the whole four-second song at 120
        app.buttons["Loop Bars…"].click()
        app.typeKey(.return, modifierFlags: [])

        // Assert
        let loop = app.staticTexts.matching(NSPredicate(format: "value BEGINSWITH 'Loop '"))
            .firstMatch
        XCTAssertTrue(loop.appears(within: 5))
    }

    @MainActor
    func testWithKeyMovedTheTabSaysToUseACapo() throws {
        // Arrange
        let app = openTab()
        XCTAssertTrue(app.descendants(matching: .any)["Chart: Tab"].appears(within: 5))

        // Act: the song up 2 frets
        app.buttons["Raise Key"].click()
        app.buttons["Raise Key"].click()

        // Assert: said, with the capo that fits
        let note = app.staticTexts.matching(
            NSPredicate(
                format: "label CONTAINS %@ OR value CONTAINS %@", "capo on fret 2", "capo on fret 2"
            )
        ).firstMatch
        XCTAssertTrue(note.appears(within: 5))
        try app.auditAccessibility()

        // Act: use it
        app.buttons["Use Capo 2"].click()

        // Assert: the tab's frets fit
        XCTAssertTrue(note.disappears(within: 5))
    }

    @MainActor
    func testASongWithoutATabOffersToImportOne() throws {
        // Act
        let app = openTab("Song A")

        // Assert
        XCTAssertTrue(app.buttons["Import Tab…"].appears(within: 5))
    }

    @MainActor
    func testARemovedTabOffersToImportOneAgain() throws {
        // Arrange
        let app = openTab()
        let tab = app.descendants(matching: .any)["Chart: Tab"]
        XCTAssertTrue(tab.appears(within: 5))

        // Act: Remove Tab, from the tab's menu, not the File menu's
        tab.rightClick()
        app.windows.firstMatch.menuItems["Remove Tab"].click()

        // Assert
        XCTAssertTrue(app.buttons["Import Tab…"].appears(within: 5))
        XCTAssertFalse(app.descendants(matching: .any)["Chart: Tab"].exists)
    }

    /// Edit › Undo Remove Tab puts the tab back from the Trash, its bars as
    /// they were, and Redo removes it again; meanwhile the panel says
    /// Undo brings it back.
    @MainActor
    func testUndoPutsARemovedTabBackAndRedoRemovesItAgain() throws {
        // Arrange
        let app = openTab()
        let tab = app.descendants(matching: .any)["Chart: Tab"]
        XCTAssertTrue(tab.appears(within: 5))

        // Act: Remove Tab, from the tab's menu
        tab.rightClick()
        app.windows.firstMatch.menuItems["Remove Tab"].click()

        // Assert: removed, the panel saying the way back
        XCTAssertTrue(app.buttons["Import Tab…"].appears(within: 5))
        let undoSaid = "Edit › Undo Remove Tab (⌘Z) brings it back."
        let undoLine = app.staticTexts.matching(
            NSPredicate(format: "label == %@ OR value == %@", undoSaid, undoSaid)
        ).firstMatch
        XCTAssertTrue(undoLine.appears(within: 5), undoSaid)

        // Act: Undo
        app.typeKey("z", modifierFlags: .command)

        // Assert: the tab back, read from its file, and Undo no longer said
        XCTAssertTrue(tab.appears(within: 5), "the tab back")
        XCTAssertTrue(tab.label.hasPrefix("Tab: Bar 1: E string 1"), tab.label)
        XCTAssertFalse(undoLine.exists)

        // Act: Redo
        app.typeKey("z", modifierFlags: [.command, .shift])

        // Assert: removed again
        XCTAssertTrue(app.buttons["Import Tab…"].appears(within: 5), "removed again")
        XCTAssertFalse(tab.exists)
    }

    /// File › Import Tab… opens the chooser over the song, and Cancel
    /// leaves its tab as it was; File › Remove Tab removes it.
    @MainActor
    func testTheFileMenuImportsAndRemovesTheTab() throws {
        // Arrange
        let app = openTab()
        XCTAssertTrue(app.descendants(matching: .any)["Chart: Tab"].appears(within: 5))

        // Act: File › Import Tab…
        app.menuBars.menuBarItems["File"].click()
        app.menuBars.menuItems["Import Tab…"].click()

        // Assert: the chooser over the song
        let chooser = app.sheets.firstMatch
        XCTAssertTrue(chooser.appears(within: 5), "the file chooser")

        // Act: cancelled
        chooser.buttons["Cancel"].click()

        // Assert: the tab as it was
        XCTAssertTrue(chooser.disappears(within: 5), "the chooser gone")
        XCTAssertTrue(app.descendants(matching: .any)["Chart: Tab"].exists, "the tab kept")

        // Act: File › Remove Tab
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Remove Tab"].click()

        // Assert
        XCTAssertTrue(app.buttons["Import Tab…"].appears(within: 5))
        app.menuBars.menuBarItems["File"].click()
        XCTAssertFalse(app.menuItems["Remove Tab"].isEnabled, "nothing left to remove")
        app.typeKey(.escape, modifierFlags: [])
    }
}
