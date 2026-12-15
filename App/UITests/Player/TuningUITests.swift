import XCTest

/// A song's tuning and capo: shift it to standard tuning, or retune.
final class TuningUITests: UITestCase {
    @MainActor
    private func openTuning() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        let tuning = app.buttons["Tuning and capo: Standard"]
        XCTAssertTrue(tuning.appears(within: 10))
        tuning.click()
        // A slow runner can take more than five seconds to show the sheet
        // (the window already disabled under it).
        XCTAssertTrue(app.sheets.firstMatch.appears(within: 10))
        return app
    }

    /// Chooses how the song was recorded, showing its choices first:
    /// hidden, it says the tuning chosen.
    @MainActor
    private func choose(_ app: XCUIApplication, tuning name: String) {
        let change = app.sheets.buttons["Change how the song was recorded"]
        XCTAssertTrue(change.appears(within: 5))
        change.click()
        let tuning = app.sheets.radioButtons[name]
        XCTAssertTrue(tuning.appears(within: 5))
        tuning.click()
    }

    /// Opening a song reads its tuning and writes nothing back: where its
    /// folder can't be written to, no save fails, so Quit has nothing of
    /// the person's to ask about.
    @MainActor
    func testOpeningASongDoesntSaveItsTuningBack() throws {
        // Arrange: Flat Song, recorded in E♭ standard, in a folder that
        // can't be written to
        let app = FixtureLibrary(songs: ["Flat Song"], readOnlySong: "Flat Song").launch()
        app.outlines["Songs"].staticTexts["Flat Song"].click()
        let tuning = app.buttons["Tuning and capo: E♭ standard (half step down)"]
        XCTAssertTrue(tuning.appears(within: 10))
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))

        // Act
        app.typeKey("q", modifierFlags: .command)

        // Assert: quit, unasked
        let quit = app.wait(for: .notRunning, timeout: 10)
        XCTAssertFalse(!quit && app.dialogs.firstMatch.exists, "asked about the song's tuning")
        XCTAssertTrue(quit, "quit")
    }

    /// A tuning taken from the library's old transpose.txt as the song
    /// opens shows, though its folder can't be written to, and Quit
    /// doesn't ask about it: the person changed nothing, and the next
    /// opening takes it again.
    @MainActor
    func testATuningFromTheOldRulesThatCantBeSavedShowsAndIsntAskedAbout() throws {
        // Arrange: Ruled Song, a half step down by the library's
        // transpose.txt, in a folder that can't be written to
        let app = FixtureLibrary(songs: ["Ruled Song"], readOnlySong: "Ruled Song").launch()
        app.outlines["Songs"].staticTexts["Ruled Song"].click()
        let ruled = app.buttons["Tuning and capo: E♭ standard (half step down)"]
        XCTAssertTrue(ruled.appears(within: 10), "taken from transpose.txt")
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))

        // Act
        app.typeKey("q", modifierFlags: .command)

        // Assert: quit, unasked
        let quit = app.wait(for: .notRunning, timeout: 10)
        XCTAssertFalse(!quit && app.dialogs.firstMatch.exists, "asked about the song's tuning")
        XCTAssertTrue(quit, "quit")
    }

    /// The person's tuning whose save waits for Try Again isn't set over
    /// from the library's old transpose.txt as the song opens again,
    /// whose save would stand in for theirs.
    @MainActor
    func testATuningWaitingToBeSavedIsntTakenFromTheOldRulesOver() throws {
        // Arrange: Ruled Song's tuning, taken from transpose.txt, changed
        // where its folder can't be written to, so that save waits
        let app = FixtureLibrary(songs: ["Ruled Song"], readOnlySong: "Ruled Song").launch()
        let sidebar = app.outlines["Songs"]
        sidebar.staticTexts["Ruled Song"].click()
        let ruled = app.buttons["Tuning and capo: E♭ standard (half step down)"]
        XCTAssertTrue(ruled.appears(within: 10), "taken from transpose.txt")
        ruled.click()
        XCTAssertTrue(app.sheets.firstMatch.appears(within: 10))
        choose(app, tuning: "Drop D")
        app.sheets.buttons["Done"].click()
        XCTAssertTrue(app.sheets.firstMatch.disappears(within: 5))
        let banner = app.descendants(matching: .any)["Library problem"]
        let waits = banner.staticTexts.matching(.words(containing: "keeps what wasn't saved"))
        XCTAssertTrue(waits.firstMatch.appears(within: 5), "the person's tuning waits")

        // Act: leave the song for Today, then come back
        sidebar.staticTexts["Today"].click()
        XCTAssertTrue(app.buttons["Tuning and capo: Drop D"].disappears(within: 10))
        sidebar.staticTexts["Ruled Song"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))

        // Assert: not taken from transpose.txt again
        XCTAssertFalse(ruled.exists)
    }

    /// A tuning chosen once the song has opened is saved, and the song
    /// opens with it again.
    @MainActor
    func testATuningChosenIsKept() throws {
        // Arrange
        let app = openTuning()
        choose(app, tuning: "Drop D")
        app.sheets.buttons["Done"].click()
        XCTAssertTrue(app.sheets.firstMatch.disappears(within: 5))

        // Act: leave the song for Today, then come back
        let sidebar = app.outlines["Songs"]
        sidebar.staticTexts["Today"].click()
        XCTAssertTrue(app.buttons["Tuning and capo: Drop D"].disappears(within: 10))
        sidebar.staticTexts["Song A"].click()

        // Assert
        XCTAssertTrue(app.buttons["Tuning and capo: Drop D"].appears(within: 10))
    }

    @MainActor
    func testADownTunedSongPlayedInStandardTuningGoesUpAHalfStep() throws {
        // Arrange
        let app = openTuning()
        choose(app, tuning: "E♭ standard (half step down)")

        // Act
        app.sheets.buttons["Shift the Song Up 1 Fret"].click()
        app.sheets.buttons["Done"].click()

        // Assert
        let key = app.staticTexts.matching(
            NSPredicate(format: "label == 'Key' AND value ENDSWITH[c] 'up 1 fret'"))
        XCTAssertTrue(key.firstMatch.appears(within: 5))
        XCTAssertTrue(app.buttons["Tuning and capo: E♭ standard (half step down)"].exists)
    }

    @MainActor
    func testACapoOfYourOwnLeavesTheSongInItsKey() throws {
        // Arrange
        let app = openTuning()
        XCTAssertTrue(app.sheets.buttons["Play As Recorded"].exists)

        // Act
        app.sheets.buttons["Raise Your capo"].click()
        app.sheets.buttons["Raise Your capo"].click()

        // Assert: what to play, and no shift on offer
        let staysInKey = NSPredicate(
            format: "label CONTAINS 'the song stays in' OR value CONTAINS 'the song stays in'")
        let advice = app.sheets.staticTexts.matching(staysInKey).firstMatch
        XCTAssertTrue(advice.appears(within: 5))
        XCTAssertFalse(app.sheets.buttons["Play As Recorded"].exists)
        let shift = app.sheets.buttons.matching(
            NSPredicate(format: "label BEGINSWITH 'Shift the Song'"))
        XCTAssertFalse(shift.firstMatch.exists)
    }

    @MainActor
    func testRetuningOpensTheTunerOnTheSongsTuning() throws {
        // Arrange
        let app = openTuning()
        choose(app, tuning: "Drop D")

        // Act
        app.sheets.buttons["Retune to Drop D…"].click()

        // Assert
        let tuner = app.windows["Tuner"]
        XCTAssertTrue(tuner.appears(within: 5))
        XCTAssertTrue(tuner.buttons["Tuning: Drop D"].appears(within: 5))
    }

    @MainActor
    func testTheTuningSheetPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = openTuning()

        // Act & Assert
        try app.auditAccessibility()
    }

    @MainActor
    func testEscapeClosesTheTuningSheet() throws {
        // Arrange
        let app = openTuning()

        // Act
        app.typeKey(.escape, modifierFlags: [])

        // Assert
        XCTAssertTrue(app.sheets.firstMatch.disappears(within: 5))
    }

    @MainActor
    func testDeleteInTheTuningSheetCountsNoMiss() throws {
        // Arrange: after the cold run, two misses in a row, one short of
        // the coach's help
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession(song: "Song A")
        XCTAssertTrue(app.buttons["Miss"].appears(within: 10))
        app.buttons["Miss"].click()
        app.typeKey(.delete, modifierFlags: [])
        app.typeKey(.delete, modifierFlags: [])
        app.typeKey("t", modifierFlags: [.command, .option])
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.appears(within: 10))

        // Act: Delete in the sheet, then close it
        app.typeKey(.delete, modifierFlags: [])
        sheet.buttons["Done"].click()

        // Assert: still two, so no help yet and the next miss is the third
        XCTAssertTrue(sheet.disappears(within: 5))
        XCTAssertTrue(app.buttons["I'm Stuck"].exists, "no help offered")
        XCTAssertFalse(app.staticTexts["Three misses in a row"].exists)
        app.typeKey(.delete, modifierFlags: [])
        XCTAssertTrue(app.staticTexts["Three misses in a row"].appears(within: 5))
    }
}
