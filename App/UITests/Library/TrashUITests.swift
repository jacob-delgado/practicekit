import XCTest

/// A song moved to the Trash and put back: the sidebar's Trash section,
/// Edit › Undo and Redo of each, and Put Back by Song › Put Back's ⌘⌫ on
/// a Trash row and by the row's menu. Which songs the Trash lists, and
/// that one emptied from it is listed nowhere, are pinned in the package
/// (`SongTrashTests`), Put Back's refusals (`SongStorageTests`), and the
/// Undo and Redo offered, by name, and ended (`TrashUndoTests`): the Edit
/// menu's items keep "Undo" as their accessibility title whatever they
/// show (`TempoUITests`), so these read them by action. They check the
/// app's glue: `SongRemoval.confirm` and `putBack`, the undo manager it
/// offers them on, a note the journal refuses, the menu's swap of
/// Move to Trash… for Put Back, the count a folded section shows, and
/// the library's read finding a song in the Trash that no move noted.
final class TrashUITests: UITestCase {
    /// Moved to the Trash, a song is listed in the Trash section, which
    /// passes the audit; Edit › Undo puts it back; moved again, its Trash
    /// row shows when it went, and that emptying the Trash removes its
    /// takes, and ⌘⌫ there puts it back and opens it in the player; so
    /// does Edit › Undo with its Trash row chosen. Along the way, the
    /// window is titled for the song in the Trash.
    @MainActor
    func testASongMovedToTheTrashIsPutBackByUndoAndByItsRow() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A", "Song B"]).launch()
        let songs = app.outlines["Songs"]
        XCTAssertTrue(songs.staticTexts["Song B"].appears(within: 10), "Song B is listed")

        // Act: Move to Trash…, from its row
        moveSongBToTheTrash(app)

        // Assert: in the Trash
        XCTAssertTrue(app.listsInTheTrashOnly("Song B"), "the Trash section lists it")
        try app.auditAccessibility()

        // Act: Edit › Undo Move to Trash
        clickEditItem("undo:", in: app)

        // Assert: back in the library
        XCTAssertTrue(app.trashSection.disappears(within: 10), "the Trash section goes")
        XCTAssertTrue(songs.staticTexts["Song B"].appears(within: 10), "Song B is listed again")

        // Act: moved again, its Trash row chosen
        moveSongBToTheTrash(app)
        XCTAssertTrue(app.listsInTheTrashOnly("Song B"), "the Trash section lists it again")
        songs.staticTexts["Song B"].click()

        // Assert: its screen says when it went, and that its takes go
        // when the Trash is emptied, and passes the audit
        let (start, end) = (
            "Moved to the Trash",
            "Emptying the Trash removes it for good, with every take recorded along with it; "
                + "its practice history stays."
        )
        let moved = app.staticTexts.matching(
            NSPredicate(
                format: "(label BEGINSWITH %@ AND label ENDSWITH %@) "
                    + "OR (value BEGINSWITH %@ AND value ENDSWITH %@)", start, end, start, end))
        XCTAssertTrue(
            moved.element(boundBy: 0).appears(within: 10),
            "it says when it went, and that its takes go with it")
        XCTAssertTrue(app.windows["Song B"].appears(within: 5), "the window titled for the song")
        try app.auditAccessibility()

        // Act: Song › Put Back's ⌘⌫
        app.typeKey(.delete, modifierFlags: .command)

        // Assert: put back, and open: only the player has a song volume
        XCTAssertTrue(app.trashSection.disappears(within: 10), "Song › Put Back puts it back")
        XCTAssertTrue(app.sliders["Song volume"].appears(within: 10), "the song opens")

        // Act: moved once more, its Trash row chosen, then Edit › Undo
        moveSongBToTheTrash(app)
        XCTAssertTrue(app.listsInTheTrashOnly("Song B"), "the Trash section lists it again")
        songs.staticTexts["Song B"].click()
        XCTAssertTrue(app.sliders["Song volume"].disappears(within: 10), "its player closed")
        clickEditItem("undo:", in: app)

        // Assert: put back, and open, as Put Back on its screen does
        XCTAssertTrue(app.trashSection.disappears(within: 10), "Undo puts it back")
        XCTAssertTrue(app.sliders["Song volume"].appears(within: 10), "the song chosen opens")
    }

    /// Put back from the menu of a row not chosen, the window stays where
    /// it was, and the song's Undo Move to Trash ends: Edit › Undo is Undo
    /// Put Back, which moves it to the Trash again, unasked, and leaves
    /// nothing more to undo; Redo puts it back.
    @MainActor
    func testAPutBackFromItsRowEndsTheMovesUndoAndOffersItsOwn() throws {
        // Arrange: in the Trash
        let app = FixtureLibrary(songs: ["Song A", "Song B"]).launch()
        let songs = app.outlines["Songs"]
        XCTAssertTrue(songs.staticTexts["Song B"].appears(within: 10), "Song B is listed")
        moveSongBToTheTrash(app)
        XCTAssertTrue(app.listsInTheTrashOnly("Song B"), "the Trash section lists it")

        // Act: Put Back, from its row's menu
        songs.staticTexts["Song B"].rightClick()
        let item = songs.menuItems["Put Back"]
        XCTAssertTrue(item.appears(within: 5), "the row's menu opens")
        item.click()

        // Assert: back, the window left where it was, as Finder's Put
        // Back leaves it: its row wasn't chosen
        XCTAssertTrue(app.trashSection.disappears(within: 10), "the Trash section goes")
        XCTAssertFalse(app.sliders["Song volume"].appears(within: 3), "the song doesn't open")

        // Act: Edit › Undo Put Back
        clickEditItem("undo:", in: app)

        // Assert: in the Trash again, unasked, with no Undo left: the
        // move's ended as it was put back
        XCTAssertTrue(app.listsInTheTrashOnly("Song B"), "Undo Put Back moves it again")
        XCTAssertFalse(app.buttons["Move to Trash"].exists, "unasked")
        XCTAssertFalse(app.isEditItemEnabled("undo:"), "nothing more to undo")

        // Act: Edit › Redo Put Back
        clickEditItem("redo:", in: app)

        // Assert: back again
        XCTAssertTrue(app.trashSection.disappears(within: 10), "Redo puts it back")
    }

    /// A move to the Trash the journal refuses as invalid, leaving it
    /// open, is said in the window at once, the folder back in the
    /// library, without Try Again: the journal would refuse it again, as
    /// the banner says of such a change (`JournalProblemsTests`).
    @MainActor
    func testAMoveToTheTrashTheJournalRefusesIsSaidWithoutTryAgain() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A", "Song B"])
        library.journal = .trashNoteRefused
        let app = library.launch()
        let songs = app.outlines["Songs"]
        XCTAssertTrue(songs.staticTexts["Song B"].appears(within: 10), "Song B is listed")

        // Act: Move to Trash…, refused
        moveSongBToTheTrash(app)

        // Assert: said without Try Again, and still listed
        let title = app.staticTexts["Couldn't Move to the Trash"]
        XCTAssertTrue(title.appears(within: 10), "the window says the move failed")
        let sentence =
            "PracticeKit couldn't move “Song B” to the Trash, and trying again won't help. "
            + "It's still in your library."
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", sentence, sentence)
            ).firstMatch.exists, "the alert says trying again won't help")
        XCTAssertFalse(app.buttons["Try Again"].exists, "Try Again can't help")
        XCTAssertTrue(app.buttons["OK"].exists, "OK puts it aside")
        try app.auditAccessibility()
        XCTAssertTrue(songs.staticTexts["Song B"].exists, "Song B is still in the library")

        // Act: OK
        app.buttons["OK"].click()

        // Assert: put aside, the song where it was
        XCTAssertTrue(title.disappears(within: 5), "OK closes the alert")
        XCTAssertFalse(app.trashSection.exists, "nothing is in the Trash")
    }

    /// A song whose folder went to the Trash with no note of it, as a
    /// crash between the move and its note leaves it, is listed in the
    /// Trash section as the library is read, not nowhere; its screen says
    /// it was found there, where its disk keeps no date of the move; and
    /// ⌘⌫ on its row puts it back. The only check of the app's glue: the
    /// library's read looking in the Trash it moves to
    /// (`AppTrash.songFolders`), and the screen saying how the song came
    /// there (`TrashedSongScreen.message`); the rules are
    /// `SongTrashTests.aReadListsASongTheTrashHoldsUnnoted` and
    /// `aSongFoundUndatedSaysItWasFound`.
    @MainActor
    func testASongTheTrashHoldsUnnotedIsListedThere() throws {
        // Arrange
        let library = FixtureLibrary(songs: ["Song A"], songsTrashedUnnoted: ["Song B"])

        // Act: launched
        let app = library.launch()

        // Assert: in the Trash
        XCTAssertTrue(app.listsInTheTrashOnly("Song B"), "the Trash section lists it")

        // Act: chosen
        app.outlines["Songs"].staticTexts["Song B"].click()

        // Assert: said found there, its move's date unknown, not moved
        // just now
        let said = "PracticeKit found it in the Trash just now."
        let found = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", said, said)
        ).firstMatch
        XCTAssertTrue(found.appears(within: 5), "its screen says it was found in the Trash")

        // Act: Song › Put Back's ⌘⌫ on its row
        app.typeKey(.delete, modifierFlags: .command)

        // Assert: put back, and open
        XCTAssertTrue(app.trashSection.disappears(within: 10), "Song › Put Back puts it back")
        XCTAssertTrue(app.sliders["Song volume"].appears(within: 10), "the song opens")
    }

    /// A song moved to the Trash in Finder, which a new window's read
    /// notes there, is listed there by the window open before too: the
    /// read that noted it says the library changed, and every window
    /// reads it again.
    @MainActor
    func testASongAnotherWindowFindsInTheTrashIsListedThereByEvery() throws {
        // Arrange: Song B moved to the Trash behind the app's back
        let app = FixtureLibrary(songs: ["Song A", "Song B"]).launch()
        XCTAssertTrue(app.outlines["Songs"].staticTexts["Song B"].appears(within: 10))
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Move Song B to the Trash in Finder"].click()
        XCTAssertFalse(app.trashSection.exists, "the window open knows nothing of it yet")

        // Act: a new window, whose read finds it there
        app.typeKey("n", modifierFlags: .command)

        // Assert: the window open before lists it there too
        XCTAssertTrue(app.windows.element(boundBy: 1).appears(within: 10), "a second window")
        let before = app.windows.element(boundBy: 1).outlines["Songs"]
        XCTAssertTrue(
            before.staticTexts["Trash"].appears(within: 10),
            "the window open before lists the Trash")
        XCTAssertTrue(
            eventually(within: 10, for: "Song B to leave its library's rows") {
                before.staticTexts.matching(
                    NSPredicate(format: "label == %@ OR value == %@", "Song B", "Song B")
                ).count == 1
            }, "Song B is in its Trash only")
    }

    /// With the Trash section folded, as a person may have left it, a
    /// song moved there leaves the library's rows and the header counts
    /// it, as Notes counts the notes in a folder: the heading's value, in
    /// words VoiceOver reads ("1 song"), its name staying "Trash"; the
    /// sidebar passes the audit. The fold is the
    /// section's own (`TrashSection`, `AppSettings.showsTrash`), given at
    /// launch as the person's setting.
    @MainActor
    func testAFoldedTrashCountsTheSongMovedThere() throws {
        // Arrange: folded
        let app = XCUIApplication()
        app.launchArguments += ["-showsTrash", "NO"]
        _ = FixtureLibrary(songs: ["Song A", "Song B"]).launch(app)
        let songs = app.outlines["Songs"]
        XCTAssertTrue(songs.staticTexts["Song B"].appears(within: 10), "Song B is listed")

        // Act
        moveSongBToTheTrash(app)

        // Assert: counted as the header's value, its row folded away
        let header = app.trashSection
        XCTAssertTrue(header.appears(within: 10), "the Trash section shows, named Trash")
        XCTAssertTrue(
            header.satisfies(within: 5) { $0.value as? String == "1 song" },
            "the header counts it, as its value")
        XCTAssertTrue(
            eventually(within: 5, for: "Song B to leave the sidebar's rows") {
                !songs.staticTexts["Song B"].exists
            }, "folded, its row isn't shown")
        try app.auditAccessibility()
    }

    /// Clicks the Edit menu's item for `action`: "undo:" or "redo:", by
    /// action, as its accessibility title stays "Undo" or "Redo".
    @MainActor
    private func clickEditItem(
        _ action: String, in app: XCUIApplication, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        app.menuBars.menuBarItems["Edit"].click()
        let item = app.menuItems[action]
        XCTAssertTrue(item.appears(within: 5), "Edit opens", file: file, line: line)
        XCTAssertTrue(item.isEnabled, "\(action) is offered", file: file, line: line)
        item.click()
    }

    /// A take saved as its song went to the Trash says so in an alert
    /// whose Put Back, the default, puts the song back, which no other
    /// command does from outside a window: Cancel leaves it in the Trash,
    /// and Put Back lists it again. What the alert says is its preview's.
    @MainActor
    func testATakeGoneWithItsSongOffersToPutTheSongBack() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A", "Song B"]).launch()
        XCTAssertTrue(app.outlines["Songs"].staticTexts["Song B"].appears(within: 10))
        moveSongBToTheTrash(app)
        XCTAssertTrue(app.listsInTheTrashOnly("Song B"), "in the Trash")
        let alert = app.dialogs.firstMatch

        // Act: the take's alert, then Cancel
        sayTheTakeWentToTheTrash(app)
        XCTAssertTrue(alert.appears(within: 5), "the take's alert shown")
        XCTAssertTrue(alert.buttons["Put Back"].exists, "Put Back offered")
        alert.buttons["Cancel"].click()

        // Assert: still in the Trash
        XCTAssertTrue(alert.disappears(within: 5), "the alert closed")
        XCTAssertTrue(app.listsInTheTrashOnly("Song B"), "Cancel leaves it in the Trash")

        // Act: the alert again, then Put Back, its default, by Return
        sayTheTakeWentToTheTrash(app)
        XCTAssertTrue(alert.appears(within: 5), "the take's alert shown again")
        alert.typeKey(.return, modifierFlags: [])

        // Assert: put back
        XCTAssertTrue(app.trashSection.disappears(within: 10), "Put Back puts it back")
        XCTAssertTrue(
            app.outlines["Songs"].staticTexts["Song B"].appears(within: 10), "Song B listed again")
    }

    /// What a take saved as Song B went to the Trash says, shown.
    @MainActor
    private func sayTheTakeWentToTheTrash(_ app: XCUIApplication) {
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Say Song B's Take Went to the Trash With It"].click()
    }

    /// Moves Song B to the Trash from its row's menu, confirming.
    @MainActor
    private func moveSongBToTheTrash(
        _ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        let songs = app.outlines["Songs"]
        songs.staticTexts["Song B"].rightClick()
        // The row's menu, not the Song menu's item of the same name.
        let item = songs.menuItems["Move to Trash…"]
        XCTAssertTrue(item.appears(within: 5), "the row's menu opens", file: file, line: line)
        item.click()
        let confirm = app.buttons["Move to Trash"]
        XCTAssertTrue(confirm.appears(within: 5), "the move is asked", file: file, line: line)
        confirm.click()
    }
}

/// What Quit asks of a take waiting for its song in the Trash.
extension TrashUITests {
    /// Quit asks about a take waiting for its song in the Trash, which
    /// Put Back could still list, and leaves it waiting on Cancel; once
    /// the Trash is emptied in Finder, the song and the take's sound gone
    /// for good, Quit quits unasked. The only check of `QuitSaves`' call
    /// of `TakeRows.waitingForSongsStillInTheTrash()`, whose rule
    /// `TakeRowsTests.aTakeWaitsForItsSongOnlyWhileTheTrashHoldsIt` pins.
    @MainActor
    func testQuitAsksAboutATakeInTheTrashOnlyWhileTheTrashHoldsItsSong() throws {
        // Arrange: a take of Song B's saved as it went to the Trash
        let app = FixtureLibrary(songs: ["Song A", "Song B"]).launch()
        XCTAssertTrue(app.outlines["Songs"].staticTexts["Song B"].appears(within: 10))
        moveSongBToTheTrash(app)
        XCTAssertTrue(app.listsInTheTrashOnly("Song B"), "in the Trash")
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Save a Take of Song B as It Goes to the Trash"].click()
        let alert = app.dialogs.firstMatch

        // Act: Quit
        app.typeKey("q", modifierFlags: .command)

        // Assert: asked about it
        let asked = alert.staticTexts["A take waits for its song in the Trash"]
        XCTAssertTrue(asked.appears(within: 10), "asked about the take at Quit")

        // Act: Cancel, then the Trash emptied in Finder, then Quit
        alert.buttons["Cancel"].click()
        XCTAssertTrue(alert.disappears(within: 5), "the question gone")
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Empty the Trash in Finder"].click()
        app.typeKey("q", modifierFlags: .command)

        // Assert: quit, unasked
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15), "quit unasked")
    }
}
