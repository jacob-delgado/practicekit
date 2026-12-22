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

    /// A tuning chosen once the song has opened is kept in the journal,
    /// and the song opens with it again.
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

    /// A capo whose shapes are harder than the song's own is offered off,
    /// in Tuning and Capo and in the chord lane, in the same words: G
    /// behind capo 2 plays barre F shapes. The only check of the offers'
    /// glue (`PlayerModel.easierCapo`, read by `TuningSheet` and
    /// `ChordLaneView`, and `PlayerModel.easiestCapoSaid`), whose rule
    /// `GuitarTuningTests.aCapoEasierThanThePersonsIsOffered` pins.
    @MainActor
    func testACapoHarderThanTheSongsOwnShapesIsOfferedOff() throws {
        // Arrange: Song Chorded, heard as G, its chords shown
        let app = FixtureLibrary(songs: ["Song Chorded"]).launch()
        app.outlines["Songs"].staticTexts["Song Chorded"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10), "the song open")
        app.typeKey("c", modifierFlags: [.command, .control])
        app.buttons["Tuning and capo: Standard"].click()
        XCTAssertTrue(app.sheets.firstMatch.appears(within: 10), "Tuning and Capo open")

        // Act: a capo on the guitar's fret 2
        app.sheets.buttons["Raise Your capo"].click()
        app.sheets.buttons["Raise Your capo"].click()

        // Assert: the sheet offers taking it off, in the chord lane's words
        XCTAssertTrue(app.sheets.buttons["Take Capo Off"].appears(within: 5), "off offered")
        let easiest = "Easiest with no capo: G shapes."
        XCTAssertTrue(
            app.sheets.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", easiest, easiest)
            ).firstMatch.exists, easiest)

        // Act: Done
        app.sheets.buttons["Done"].click()

        // Assert: the sheet gone, and the chord lane says why, in the
        // sheet's words, found in the page so the sheet's line can't answer
        XCTAssertTrue(app.sheets.firstMatch.disappears(within: 5), "Tuning and Capo closed")
        let said = "Easiest with no capo: G shapes."
        let page = app.descendants(matching: .any)["Detail"].firstMatch
        let offer = page.staticTexts.matching(
            NSPredicate(format: "label == %@ OR value == %@", said, said)
        ).firstMatch
        XCTAssertTrue(offer.appears(within: 5), said)

        // Act: taken off
        app.buttons["Take Capo Off"].click()

        // Assert
        XCTAssertTrue(offer.disappears(within: 5), "no offer once the capo is off")
    }

    @MainActor
    func testTheBandsCapoGoesUpToTheTwelfthFret() throws {
        // Arrange
        let app = openTuning()
        let change = app.sheets.buttons["Change how the song was recorded"]
        XCTAssertTrue(change.appears(within: 5))
        change.click()
        let raise = app.sheets.buttons["Raise Band's capo"]
        XCTAssertTrue(raise.appears(within: 5))

        // Act
        for _ in 0..<12 { raise.click() }

        // Assert: on the 12th, as high as a capo goes, said as recorded
        let twelfth = NSPredicate(
            format: "label == %@ AND value == %@", "Band's capo", "Fret 12")
        XCTAssertTrue(app.sheets.staticTexts.matching(twelfth).firstMatch.appears(within: 5))
        XCTAssertFalse(raise.isEnabled)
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
