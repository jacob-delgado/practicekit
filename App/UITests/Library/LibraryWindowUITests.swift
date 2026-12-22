import XCTest

final class LibraryWindowUITests: UITestCase {
    private var library: FixtureLibrary?

    override func setUp() {
        super.setUp()
        library = FixtureLibrary(songs: [])
    }

    @MainActor
    func testWithNoSongsTodayOffersAnImport() throws {
        // Act
        let app = try XCTUnwrap(library).launch()

        // Assert: a way forward, not a song row that can't be chosen
        let song = app.groups["Song to work on today"]
        XCTAssertTrue(song.appears(within: 10))
        XCTAssertTrue(
            song.staticTexts["Import a song to practice with it. The drills below don't need one."]
                .exists)
        XCTAssertTrue(song.buttons["Import Songs…"].isEnabled)
    }

    @MainActor
    func testASongThatCantBeOpenedIsNamedAndTheRestListed() throws {
        // Act: a library with a song, and a song whose folder is locked
        let app = FixtureLibrary(songs: ["Song A"], lockedSong: "Locked Song").launch()

        // Assert: the song listed, the folder named with where to look
        let banner = app.descendants(matching: .any)["Library problem"]
        XCTAssertTrue(banner.appears(within: 10))
        let named = NSPredicate(
            format: "label BEGINSWITH %@ OR value BEGINSWITH %@",
            "Couldn't open the folder “Songs/", "Couldn't open the folder “Songs/")
        XCTAssertTrue(banner.staticTexts.matching(named).firstMatch.exists)
        XCTAssertTrue(banner.buttons["Show in Finder"].exists)
        XCTAssertTrue(banner.buttons["Try Again"].exists)
        XCTAssertTrue(app.outlines["Songs"].staticTexts["Song A"].exists)
        XCTAssertFalse(app.outlines["Songs"].staticTexts["Locked Song"].exists)
    }

    @MainActor
    func testADamagedFileSetAsideCanBeShownInFinder() throws {
        // Arrange: a song whose section rigs file is damaged
        let app = FixtureLibrary(songs: ["Song Damaged"]).launch()

        // Act
        app.outlines["Songs"].staticTexts["Song Damaged"].click()

        // Assert: the file kept beside the song can be found
        let banner = app.descendants(matching: .any)["Library problem"]
        XCTAssertTrue(banner.appears(within: 10))
        XCTAssertTrue(banner.buttons["Show in Finder"].exists)
    }

    /// What quitting would lose is asked about first: a change that
    /// couldn't be saved, waiting for Try Again.
    @MainActor
    func testQuittingWithAChangeNotSavedAsksFirst() throws {
        // Arrange: a change to a song whose folder can't be written to,
        // Playback › Slower
        let app = FixtureLibrary(songs: ["Song A"], readOnlySong: "Song A").launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.typeKey("-", modifierFlags: [])
        // Its speed, or its key as heard, whichever failed last
        let notSaved = "Couldn't save Song A's "
        let banner = app.descendants(matching: .any)["Library problem"]
        XCTAssertTrue(
            banner.staticTexts.matching(
                NSPredicate(
                    format: "label BEGINSWITH %@ OR value BEGINSWITH %@", notSaved, notSaved)
            ).firstMatch.appears(within: 10))

        // Act
        app.typeKey("q", modifierFlags: .command)

        // Assert: asked, naming only what changed and what quitting does to
        // the song, and Cancel keeps the app open
        let alert = app.dialogs.firstMatch
        XCTAssertTrue(alert.buttons["Quit Anyway"].appears(within: 5))
        XCTAssertTrue(alert.buttons["Try Again"].exists)
        // "Still", as Quit tried it again before asking
        let speedOnly =
            "Still couldn't save Song A's speed. If you quit now, Song A opens next time as it "
            + "was before this change."
        XCTAssertTrue(
            alert.staticTexts.matching(
                NSPredicate(
                    format: "label BEGINSWITH %@ OR value BEGINSWITH %@", speedOnly, speedOnly)
            ).firstMatch.exists)
        alert.buttons["Cancel"].click()
        XCTAssertTrue(alert.disappears(within: 5))
        XCTAssertTrue(app.buttons["Play"].exists)
    }

    /// A change that couldn't be saved plays on as its song opens again,
    /// as the notice says what wasn't saved is kept while PracticeKit is
    /// open.
    @MainActor
    func testASongOpensAgainWithAChangeThatCouldntBeSaved() throws {
        // Arrange: Song A slowed where its folder can't be written to
        let app = FixtureLibrary(songs: ["Song A"], readOnlySong: "Song A").launch()
        let sidebar = app.outlines["Songs"]
        sidebar.staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))
        app.typeKey("-", modifierFlags: [])
        XCTAssertTrue(app.staticTexts["95%"].appears(within: 5), "the key slows it")
        // Its speed, or its key as heard, whichever failed last
        let notSaved = "Couldn't save Song A's "
        let banner = app.descendants(matching: .any)["Library problem"]
        XCTAssertTrue(
            banner.staticTexts.matching(
                NSPredicate(
                    format: "label BEGINSWITH %@ OR value BEGINSWITH %@", notSaved, notSaved)
            ).firstMatch.appears(within: 10), "not saved")

        // Act: leave the song for Today, near the sidebar's top, as the
        // notice leaves a later row under Settings…, then come back
        sidebar.staticTexts["Today"].click()
        let closed = app.staticTexts["95%"].disappears(within: 10)
        sidebar.staticTexts["Song A"].click()

        // Assert
        XCTAssertTrue(closed, "the song closes")
        XCTAssertTrue(app.staticTexts["95%"].appears(within: 10), "Song A plays the change kept")
    }

    /// Songs still importing are asked about before Quit stops them, by
    /// name, and Keep Importing, Return's, keeps them going, as Escape does.
    @MainActor
    func testQuittingWhileSongsImportAsksFirst() throws {
        // Arrange: Song One holds separating, so Song Two waits
        let app = FixtureLibrary(
            songs: [], imports: ["Song One", "Song Two"], importHolds: .separation
        ).launch()
        XCTAssertTrue(app.buttons["Don't Import"].appears(within: 10), "Song Two waiting")

        // Act: Quit
        app.typeKey("q", modifierFlags: .command)

        // Assert: asked, the count in the title and the names in the text
        let alert = app.dialogs.firstMatch
        XCTAssertTrue(alert.buttons["Keep Importing"].appears(within: 5))
        XCTAssertTrue(alert.buttons["Quit Anyway"].exists)
        XCTAssertTrue(alert.staticTexts["2 songs are still importing"].exists)
        let both = "If you quit now, Song One and Song Two stop,"
        XCTAssertTrue(
            alert.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", both, both)
            ).firstMatch.exists)

        // Act: Escape
        app.typeKey(.escape, modifierFlags: [])

        // Assert: kept importing
        XCTAssertTrue(alert.disappears(within: 5))
        XCTAssertTrue(app.buttons["Don't Import"].exists, "Song Two still waiting")

        // Act: Quit, then Return
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(alert.buttons["Keep Importing"].appears(within: 5))
        app.typeKey(.return, modifierFlags: [])

        // Assert: kept importing
        XCTAssertTrue(alert.disappears(within: 5))
        XCTAssertTrue(app.buttons["Don't Import"].exists, "Song Two still waiting")
    }

    /// Quit asks about no song of a window already closed: its import
    /// ended as it closed, so none of its songs would import, though its
    /// model stays until another window opens.
    @MainActor
    func testQuittingOnceTheLastWindowClosedAsksNothingOfItsSongs() throws {
        // Arrange: Song One holds separating, so Song Two waits; the window
        // closed
        let app = FixtureLibrary(
            songs: [], imports: ["Song One", "Song Two"], importHolds: .separation
        ).launch()
        XCTAssertTrue(app.buttons["Don't Import"].appears(within: 10), "Song Two waiting")
        app.typeKey("w", modifierFlags: .command)
        XCTAssertTrue(app.windows.firstMatch.disappears(within: 5), "the last window closed")

        // Act
        app.typeKey("q", modifierFlags: .command)

        // Assert: quit, unasked
        let quit = app.wait(for: .notRunning, timeout: 10)
        XCTAssertFalse(!quit && app.dialogs.firstMatch.exists, "asked about the window's songs")
        XCTAssertTrue(quit, "quit")
    }

    /// A sheet asked for from the menu bar while another shows on the
    /// window waits: Share Practice Report… chosen under the export sheet
    /// kept the export sheet from closing on Cancel (2026-12-14).
    @MainActor
    func testASheetAskedForUnderAnotherDoesntOpenOnceItCloses() throws {
        // Arrange: the export sheet showing, then Share Practice Report…
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.windows.firstMatch.appears(within: 10))
        app.typeKey("e", modifierFlags: .command)
        XCTAssertTrue(app.sheets.staticTexts["Export Practice Mixes"].appears(within: 10))
        app.menuBars.menuBarItems["File"].click()
        let share = app.menuItems["Share Practice Report…"]
        XCTAssertTrue(share.appears(within: 5))
        let isOffered = share.isEnabled
        if isOffered { share.click() } else { app.typeKey(.escape, modifierFlags: []) }

        // Act
        app.sheets.buttons["Cancel"].click()

        // Assert
        XCTAssertTrue(app.sheets.staticTexts["Export Practice Mixes"].disappears(within: 5))
        XCTAssertTrue(
            app.sheets.staticTexts["Share Practice Report"].staysAway(for: 2),
            isOffered ? "offered under the sheet" : "dimmed under the sheet")
    }

    @MainActor
    func testMainWindowPassesTheAccessibilityAudit() throws {
        // Arrange
        let app = try XCTUnwrap(library).launch()
        XCTAssertTrue(app.staticTexts["Today"].appears(within: 10))

        // Act & Assert
        try app.auditAccessibility()
    }

    /// A new title the journal refuses as invalid is said without Try
    /// Again, which it would refuse again, as the banner says of such a
    /// change (`JournalProblemsTests`); OK puts it aside, the song keeping
    /// its title. The only check of `SongRename`'s refusal.
    @MainActor
    func testARenameTheJournalRefusesIsSaidWithoutTryAgain() throws {
        // Arrange: the sheet, from the row
        var library = FixtureLibrary(songs: ["Song A"])
        library.journal = .renameRefused
        let app = library.launch()
        let songs = app.outlines["Songs"]
        XCTAssertTrue(songs.staticTexts["Song A"].appears(within: 10), "Song A is listed")
        songs.staticTexts["Song A"].rightClick()
        songs.menuItems["Rename…"].click()
        let field = app.sheets.textFields.firstMatch
        XCTAssertTrue(field.appears(within: 5), "the sheet asks")

        // Act: a new title, refused
        field.click()
        field.typeKey("a", modifierFlags: .command)
        field.typeText("Harbor Road\r")

        // Assert: said without Try Again, the title as it was
        let title = app.staticTexts["Couldn't Rename the Song"]
        XCTAssertTrue(title.appears(within: 10), "the window says the title wasn't saved")
        let sentence =
            "PracticeKit couldn't save the new title for “Song A”, and trying again won't help."
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", sentence, sentence)
            ).firstMatch.exists, "the alert says trying again won't help")
        XCTAssertFalse(app.buttons["Try Again"].exists, "Try Again can't help")
        XCTAssertTrue(songs.staticTexts["Song A"].exists, "Song A keeps its title")

        // Act: OK
        app.buttons["OK"].click()

        // Assert: put aside
        XCTAssertTrue(title.disappears(within: 5), "OK closes the alert")
        XCTAssertFalse(songs.staticTexts["Harbor Road"].exists, "nothing was renamed")
    }

    /// A song renamed from its row keeps its place, its practice and its
    /// files: only its title changes, in the list and as it opens. Along
    /// the way, the only check of File › Rename Song…, the row's Rename…
    /// in the menu bar, as the HIG asks: it renames the song the window
    /// shows.
    @MainActor
    func testASongRenamedFromItsRowOrFileIsListedByItsNewTitle() throws {
        // Arrange: the sheet, asking with the song's title
        let app = FixtureLibrary(songs: ["Song A", "Song B"]).launch()
        let songs = app.outlines["Songs"]
        XCTAssertTrue(songs.staticTexts["Song B"].appears(within: 10))
        songs.staticTexts["Song B"].rightClick()
        let item = songs.menuItems["Rename…"]
        XCTAssertTrue(item.appears(within: 5))
        item.click()
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.staticTexts["Rename Song"].appears(within: 5))
        let field = sheet.textFields.firstMatch
        XCTAssertEqual(field.value as? String, "Song B")
        try app.auditAccessibility()

        // Act
        field.click()
        field.typeKey("a", modifierFlags: .command)
        field.typeText("Harbor Road\r")

        // Assert
        XCTAssertTrue(songs.staticTexts["Harbor Road"].appears(within: 10))
        XCTAssertTrue(songs.staticTexts["Song B"].disappears(within: 5))
        XCTAssertTrue(songs.staticTexts["Song A"].exists)
        songs.staticTexts["Harbor Road"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))

        // Act: File › Rename Song…, the song open
        app.menuBars.menuBarItems["File"].click()
        app.menuBars.menuItems["Rename Song…"].click()
        XCTAssertTrue(
            sheet.staticTexts["Rename Song"].appears(within: 5), "File › Rename Song… asks")
        XCTAssertEqual(field.value as? String, "Harbor Road", "the song the window shows")
        field.click()
        field.typeKey("a", modifierFlags: .command)
        field.typeText("Night Drive\r")

        // Assert
        XCTAssertTrue(songs.staticTexts["Night Drive"].appears(within: 10), "renamed from File")
    }
}
