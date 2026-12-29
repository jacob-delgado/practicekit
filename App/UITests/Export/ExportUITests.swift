import XCTest

final class ExportUITests: UITestCase {
    @MainActor
    private func openExportSheet(songs: [String] = ["Song A"]) -> XCUIApplication {
        let app = FixtureLibrary(songs: songs).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.typeKey("e", modifierFlags: .command)
        XCTAssertTrue(app.staticTexts["Export Practice Mixes"].appears(within: 10))
        return app
    }

    @MainActor
    func testExportingASongMakesItsPracticeMixes() throws {
        // Arrange
        let app = openExportSheet()
        app.checkBoxes["Also make the first four mixes at 75% speed"].click()

        // Act
        app.buttons["Export"].click()

        // Assert: made
        XCTAssertTrue(app.staticTexts["Made 8 mixes."].appears(within: 60))
        XCTAssertTrue(app.buttons["Show in Finder"].exists)

        // Act: Escape
        app.typeKey(.escape, modifierFlags: [])

        // Assert: closed, as a Mac sheet closes
        XCTAssertTrue(
            app.staticTexts["Export Practice Mixes"].disappears(within: 10),
            "the sheet closed by Escape")
    }

    @MainActor
    func testTheSheetSaysHowManyMixesItMakesAndWhere() throws {
        // Arrange
        let app = openExportSheet()
        let said = { (start: String) in
            app.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", start, start)
            ).firstMatch
        }
        XCTAssertTrue(
            said("Makes 12 mixes of Song A: no guitar,").appears(within: 10))
        let slower = said("“@75%” means at 75% speed")
        let quieter = said("“-12dB” means")
        XCTAssertFalse(quieter.exists, "the file names' key starts closed")

        // Act: what the file names mean
        app.sheets.buttons["What the file names mean"].click()

        // Assert: then put away
        XCTAssertTrue(quieter.appears(within: 5))
        XCTAssertTrue(slower.exists)
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(quieter.disappears(within: 5))

        // Act
        app.checkBoxes["Also make the first four mixes at 75% speed"].click()

        // Assert: counted again, with where they go, and no speed named
        let counted = said("Makes 8 mixes of Song A: no guitar,")
        XCTAssertTrue(counted.appears(within: 10))
        let text = (counted.value as? String) ?? counted.label
        XCTAssertTrue(text.hasSuffix("They go in “mixes” in the song's folder in your library."))
    }

    /// The sheet keeps one height, at the smallest window too: neither the
    /// file names' key nor a choice, nor the words a choice changes, moves
    /// what is under the pointer, and
    /// Cancel and Export stay in reach above the window's bottom.
    @MainActor
    func testTheSheetKeepsOneHeightWithItsButtonsInReachAtTheSmallestWindow() throws {
        // Arrange: the smallest window
        let app = FixtureLibrary(songs: ["Song A"], screen: "800x600").launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.typeKey("e", modifierFlags: .command)
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.staticTexts["Export Practice Mixes"].appears(within: 10))
        let key = sheet.buttons["What the file names mean"]
        XCTAssertTrue(key.appears(within: 10))
        let replace = sheet.checkBoxes["Replace mixes already made"]
        let (sheetBefore, replaceBefore) = (sheet.frame, replace.frame)

        // Act: the key opened, then Replace ticked, then equal loudness
        // unticked, which says what it does in other words
        key.click()
        XCTAssertTrue(app.popovers.firstMatch.appears(within: 5))
        let sheetWithKey = sheet.frame
        app.typeKey(.escape, modifierFlags: [])
        replace.click()
        let replaceTicked = replace.frame
        sheet.checkBoxes["Make every mix equally loud"].click()

        // Assert
        let window = app.windows.firstMatch.frame
        XCTAssertEqual(sheetWithKey, sheetBefore, "the key moved the sheet")
        XCTAssertEqual(replaceTicked, replaceBefore, "Replace moved as it was ticked")
        XCTAssertEqual(replace.frame, replaceBefore, "Replace moved as equal loudness changed")
        XCTAssertEqual(sheet.frame, sheetBefore, "Replace moved the sheet")
        for name in ["Cancel", "Export"] {
            let button = sheet.buttons[name]
            XCTAssertTrue(button.isHittable, "\(name) out of reach")
            XCTAssertTrue(window.contains(button.frame), "\(name) past the window's bottom")
        }
    }

    /// Once every mix is made, the sheet says where they are, and Show in
    /// Finder takes Export's place; Replace brings Export back.
    @MainActor
    func testEveryMixMadeOffersShowInFinderInExportsPlace() throws {
        // Arrange: every mix of Song A made, without the slower copies
        let app = openExportSheet()
        app.checkBoxes["Also make the first four mixes at 75% speed"].click()
        app.buttons["Export"].click()
        XCTAssertTrue(app.staticTexts["Made 8 mixes."].appears(within: 60))
        app.sheets.buttons["Done"].click()
        XCTAssertTrue(app.sheets.firstMatch.disappears(within: 5))

        // Act: the sheet again
        app.typeKey("e", modifierFlags: .command)

        // Assert
        let made = "Every mix of Song A is already made, in “mixes” in the song's folder in your"
        XCTAssertTrue(
            app.sheets.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", made, made)
            ).firstMatch.appears(within: 10))
        XCTAssertTrue(app.sheets.buttons["Show in Finder"].appears(within: 5))
        XCTAssertFalse(app.sheets.buttons["Export"].exists)

        // Act
        app.sheets.checkBoxes["Replace mixes already made"].click()

        // Assert
        XCTAssertTrue(app.sheets.buttons["Export"].appears(within: 10))
        XCTAssertFalse(app.sheets.buttons["Show in Finder"].exists)
    }

    /// A song recorded off A = 440 Hz says on a line of its own that its
    /// mixes are put in tune with it, never mid-paragraph.
    @MainActor
    func testARetuningIsSaidOnALineOfItsOwn() throws {
        // Arrange
        let notice =
            "Song Detuned was recorded 22 cents flat. Its mixes are put in tune with "
            + "A\u{00A0}=\u{00A0}440\u{00A0}Hz, to match a guitar tuned with a tuner."
        let app = FixtureLibrary(songs: ["Song Detuned"]).launch()
        app.outlines["Songs"].staticTexts["Song Detuned"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))

        // Act
        app.typeKey("e", modifierFlags: .command)

        // Assert
        let line = app.sheets.staticTexts.matching(
            NSPredicate(format: "label == %@ OR value == %@", notice, notice)
        ).firstMatch
        XCTAssertTrue(line.appears(within: 10))
    }

    /// While the export sheet shows, the File and Song menus' commands
    /// that would show another sheet or a panel are dimmed, as one asked
    /// for meanwhile kept the first from closing, and so are those that
    /// change the song behind it; Cancel brings them back, and ⌘E dims
    /// them again.
    @MainActor
    func testTheMenusSheetsAreDimmedUnderTheExportSheet() throws {
        // Arrange
        let app = openExportSheet()
        let inFile = [
            "New Setlist…", "Import Songs…", "Export Practice Mixes…", "Share Practice Report…",
        ]
        let inSong = [
            "Rename…", "Choose Artwork…", "Add to Setlist › New Setlist with This Song",
            "Song Status › Working On", "Move to Trash…",
        ]
        let sheets = inFile + inSong
        let enabledInMenus = {
            app.enabledItems(in: "File", of: inFile) + app.enabledItems(in: "Song", of: inSong)
        }

        // Act: the menus, the sheet in front
        let underTheSheet = enabledInMenus()

        // Assert
        XCTAssertEqual(underTheSheet, [], "dimmed under the sheet")

        // Act: Cancel
        app.sheets.buttons["Cancel"].click()
        XCTAssertTrue(app.sheets.firstMatch.disappears(within: 5))
        let afterCancel = enabledInMenus()

        // Assert
        XCTAssertEqual(afterCancel, sheets, "back once the sheet is gone")

        // Act: the sheet again
        app.typeKey("e", modifierFlags: .command)
        XCTAssertTrue(app.sheets.staticTexts["Export Practice Mixes"].appears(within: 10))
        let underItAgain = enabledInMenus()

        // Assert
        XCTAssertEqual(underItAgain, [], "dimmed again under the sheet shown again")
    }

    @MainActor
    func testWithNoSongChosenThisSongIsDimmed() throws {
        // Arrange: on Today, no song chosen
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.staticTexts["Today"].appears(within: 10))

        // Act
        app.typeKey("e", modifierFlags: .command)

        // Assert
        XCTAssertTrue(app.staticTexts["Export Practice Mixes"].appears(within: 10))
        XCTAssertFalse(app.radioButtons["This song"].isEnabled)
        XCTAssertEqual(app.radioButtons["All songs"].value as? Int, 1)
    }

    @MainActor
    func testWithNoSongsTheSheetOffersAnImport() throws {
        // Arrange: no songs
        let app = FixtureLibrary(songs: []).launch()
        XCTAssertTrue(app.staticTexts["Today"].appears(within: 10))
        app.typeKey("e", modifierFlags: .command)
        let sheet = app.sheets.staticTexts["Export Practice Mixes"]
        XCTAssertTrue(sheet.appears(within: 10))
        XCTAssertFalse(app.sheets.buttons["Export"].exists)

        // Act
        app.sheets.buttons["Import Songs…"].click()

        // Assert: the sheet gone, and the panel to choose songs open
        XCTAssertTrue(sheet.disappears(within: 5))
        XCTAssertTrue(app.sheets.firstMatch.appears(within: 5))
    }

    @MainActor
    func testStoppingAnExportSaysItWasStopped() throws {
        // Arrange: eight songs, so it's surely still going when Stop is
        // clicked
        let app = openExportSheet(songs: "ABCDEFGH".map { "Song \($0)" })
        app.radioButtons["All songs"].click()
        app.buttons["Export"].click()
        let stop = app.buttons["Stop"]
        XCTAssertTrue(stop.appears(within: 10))

        // Act
        stop.click()

        // Assert: stopped, not "every mix was already there"; the many
        // songs' mixes offered to copy into one folder, as Finder can't
        // show them together
        let stopped = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Stopped ' OR value BEGINSWITH 'Stopped '"))
        XCTAssertTrue(stopped.firstMatch.appears(within: 60))
        XCTAssertFalse(app.staticTexts["Every mix was already there."].exists)
        XCTAssertTrue(
            app.sheets.buttons["Copy Mixes To…"].isEnabled, "the mixes offered to copy")
        XCTAssertFalse(app.sheets.buttons["Show in Finder"].exists)
    }

    /// A copy stopped while it still lists the songs' mixes, before its
    /// first count, says it's stopping, never that it's copying.
    @MainActor
    func testACopyStoppedBeforeItsFirstCountSaysItsStopping() throws {
        // Arrange: a copy of many songs' mixes, none counted yet
        let app = FixtureLibrary(songs: ["Song A"], heldExport: .copyUncounted).launch()
        let copying = app.sheets.staticTexts["Copying the mixes…"]
        XCTAssertTrue(copying.appears(within: 10), "the copy listing the mixes")

        // Act
        app.sheets.buttons["Stop"].click()

        // Assert
        XCTAssertTrue(
            app.sheets.staticTexts["Stopping after copying this mix…"].appears(within: 5),
            "stopping said")
        XCTAssertFalse(copying.exists, "no longer said to be copying")
    }

    /// ⌘E under the running export's sheet is dimmed: the export goes on,
    /// shown, never a second one's choices.
    @MainActor
    func testExportChosenUnderTheExportSheetLeavesTheExportAlone() throws {
        // Arrange: eight songs, so it's surely still going when chosen again
        let app = openExportSheet(songs: "ABCDEFGH".map { "Song \($0)" })
        app.radioButtons["All songs"].click()
        app.buttons["Export"].click()
        let stop = app.buttons["Stop"]
        XCTAssertTrue(stop.appears(within: 10))

        // Act
        app.typeKey("e", modifierFlags: .command)

        // Assert: still exporting, not a second export's choices
        XCTAssertTrue(app.buttons["Export"].staysAway(for: 2))
        XCTAssertTrue(stop.exists)
        stop.click()
        let stopped = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Stopped ' OR value BEGINSWITH 'Stopped '"))
        XCTAssertTrue(stopped.firstMatch.appears(within: 60))
    }

    /// The sheet closed by Cancel, or by Done once it exported, ⌘E opens it
    /// again: the File menu follows the sheet as it goes, not only as it
    /// comes.
    @MainActor
    func testExportOpensAgainAfterCancelAndAfterDone() throws {
        // Arrange
        let app = openExportSheet()
        let title = app.staticTexts["Export Practice Mixes"]

        // Act: Cancel, then ⌘E
        app.buttons["Cancel"].click()
        XCTAssertTrue(title.disappears(within: 10))
        app.typeKey("e", modifierFlags: .command)

        // Assert: open again, on its choices
        XCTAssertTrue(app.buttons["Export"].appears(within: 10))

        // Act: export, Done, then ⌘E
        app.checkBoxes["Also make the first four mixes at 75% speed"].click()
        app.buttons["Export"].click()
        XCTAssertTrue(app.buttons["Done"].appears(within: 60))
        app.buttons["Done"].click()
        XCTAssertTrue(title.disappears(within: 10))
        app.typeKey("e", modifierFlags: .command)

        // Assert: open again, on its choices, every mix made now
        XCTAssertTrue(app.buttons["Show in Finder"].appears(within: 10))
        XCTAssertTrue(app.checkBoxes["Replace mixes already made"].exists)
    }

    @MainActor
    func testTheExportSheetPassesTheAccessibilityAudit() throws {
        // Arrange: with the 75% copies off, and audited once the mixes are
        // counted, as the count changes the sentence and Export. The audit
        // on CI's macOS 27.0.1 formats an element's text as a printf
        // format: the sentence's "75% speed" reads as "% s", and
        // testmanagerd crashed reading a string that wasn't there each time
        // the copies were on, and passed each time they were off
        // (2026-12-12). macOS 27.2's audit doesn't.
        let app = openExportSheet()
        let slowerCopies = app.checkBoxes["Also make the first four mixes at 75% speed"]
        if slowerCopies.value as? Int == 1 { slowerCopies.click() }
        let counted = app.staticTexts.matching(
            NSPredicate(
                format: "(label BEGINSWITH %@ AND NOT label CONTAINS %@) "
                    + "OR (value BEGINSWITH %@ AND NOT value CONTAINS %@)",
                "Makes ", "%", "Makes ", "%")
        ).firstMatch
        XCTAssertTrue(counted.appears(within: 10))

        // Act & Assert
        try app.auditAccessibility()
    }

    @MainActor
    func testExportingAsMP3MakesMP3s() throws {
        // Arrange
        let app = openExportSheet()
        let mp3 = app.radioButtons["MP3"]
        XCTAssertTrue(mp3.appears(within: 5), "MP3 offered")
        mp3.click()

        // Act
        app.buttons["Export"].click()

        // Assert
        let made = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH 'Made ' OR value BEGINSWITH 'Made '"))
        XCTAssertTrue(made.firstMatch.appears(within: 60))
    }
}
