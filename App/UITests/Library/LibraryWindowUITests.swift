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

    /// A library slow to read, as on a sleeping drive, says it is being
    /// read, where the window was blank until its songs came, and passes
    /// the audit so; Import, where a song added is, shows as it is read;
    /// after ten seconds, the window offers another library, the sidebar
    /// left where it was, opening the folder chooser Settings' Choose…
    /// opens, its button named for what it does; a visit to Import and
    /// back keeps the ten seconds counted, never starting them again;
    /// once read, its screen comes in its place.
    @MainActor
    func testALibrarySlowToReadSaysItIsBeingRead() throws {
        // Act: launched with the library's read held, as a slow drive holds it
        let app = FixtureLibrary(songs: ["Song A"], libraryReadHeld: true).launch()

        // Assert: said, a second in, and nothing in the window fails the audit
        let reading = app.staticTexts["Reading your library…"]
        XCTAssertTrue(reading.appears(within: 10), "the read said in the window")
        try app.auditAccessibility()

        // Act: Import chosen, then the read left a while
        app.outlines["Songs"].staticTexts["Import"].click()

        // Assert: its screen shown as the library is read
        XCTAssertTrue(app.staticTexts["Drop Songs Here"].appears(within: 5), "Import shown")
        XCTAssertFalse(reading.exists, "Import not behind the read")

        // Act: back to Today, after ten seconds
        app.outlines["Songs"].staticTexts["Today"].click()
        let another = app.buttons["Choose Another Library…"]
        XCTAssertTrue(another.appears(within: 15), "another library offered")
        XCTAssertTrue(
            app.outlines["Songs"].staticTexts["Today"].isHittable, "the sidebar left where it was")
        another.click()

        // Assert: the folder chooser opens, and Cancel leaves the read as it was
        let cancel = app.sheets.buttons["Cancel"]
        XCTAssertTrue(cancel.appears(within: 5), "the folder chooser shown")
        XCTAssertTrue(app.sheets.buttons["Choose Library"].exists, "its button says what it does")
        cancel.click()
        XCTAssertTrue(app.sheets.firstMatch.disappears(within: 5), "the chooser closed")
        XCTAssertTrue(reading.exists, "the read still said")

        // Act: Import and back
        app.outlines["Songs"].staticTexts["Import"].click()
        XCTAssertTrue(app.staticTexts["Drop Songs Here"].appears(within: 5), "Import shown")
        app.outlines["Songs"].staticTexts["Today"].click()

        // Assert: another library still offered, the ten seconds not
        // started again
        XCTAssertTrue(another.appears(within: 3), "another library offered at once")

        // Act: the drive answers
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Let the Library Be Read"].click()

        // Assert: the songs listed and Today shown in its place
        XCTAssertTrue(
            app.outlines["Songs"].staticTexts["Song A"].appears(within: 10), "the song listed")
        XCTAssertTrue(reading.disappears(within: 5), "the read no longer said")
        XCTAssertFalse(another.exists, "another library no longer offered")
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

    /// ⌘O opens a report or a reply, as a Mac app's Open… does: its
    /// panel asks which.
    @MainActor
    func testCommandOAsksForAReportOrReply() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))

        // Act
        app.typeKey("o", modifierFlags: .command)

        // Assert
        let panel = app.dialogs.firstMatch
        XCTAssertTrue(panel.appears(within: 5), "the panel asks for a report or a reply")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(panel.disappears(within: 5), "Escape puts it away")
    }

    /// The File menu keeps the HIG's order (*The menu bar*, File menu),
    /// every item and every separator ("") pinned: what makes something
    /// new, then Open, then Close; what comes into the library; what goes
    /// out, a reply too; and who's practicing, before the UI tests' own
    /// commands. Close below a dozen of the app's own commands was hard to
    /// find (2026-12-14's HIG review); what acts on the song chosen is the
    /// Song menu's (`SongMenuUITests`).
    @MainActor
    func testTheFileMenuKeepsTheHIGsOrder() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        // The two separators before Close are SwiftUI's own, around the
        // empty Save group: a bare app of two WindowGroups and Settings,
        // with no commands, draws them the same (measured 2026-12-29), so
        // they are pinned as found, not chosen.
        let order = [
            "New", "New Setlist…", "Open Report or Reply…", "", "", "Close", "Close All", "",
            "Import Songs…", "", "Export Practice Mixes…", "Share Practice Report…",
            "Send Reply…", "", "Who's Practicing", "Review This Week's Report",
            "Review This Week's Report From a Copy", "Take In a Reply to This Week's Report",
            "Let the Practice History Update", "Let the Library Be Read", "Pedal: Clean",
            "Pedal: Miss", "Key Repeat: K", "Key Repeat: Return",
            "Move Song B to the Trash in Finder", "Say Song B's Take Went to the Trash With It",
            "Save a Take of Song B as It Goes to the Trash", "Empty the Trash in Finder",
            "Choose a Picture as the Artwork", "Choose a Song File Without Artwork as the Artwork",
        ]

        // Act
        let titles = app.titles(inMenu: "File")

        // Assert
        XCTAssertEqual(
            titles, order, "the File menu in the HIG's order: \(titles.joined(separator: " | "))")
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
            "PracticeKit couldn't save “Harbor Road” as the title of “Song A”, and trying again "
            + "won't help. The song keeps its name."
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
    /// the way, the only check of Song › Rename…, the row's Rename… in
    /// the menu bar, as the HIG asks: it renames the song the window
    /// shows.
    @MainActor
    func testASongRenamedFromItsRowOrTheSongMenuIsListedByItsNewTitle() throws {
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

        // Act: Song › Rename…, the song open
        app.menuBars.menuBarItems["Song"].click()
        app.menuBars.menuItems["Rename…"].click()
        XCTAssertTrue(sheet.staticTexts["Rename Song"].appears(within: 5), "Song › Rename… asks")
        XCTAssertEqual(field.value as? String, "Harbor Road", "the song the window shows")
        field.click()
        field.typeKey("a", modifierFlags: .command)
        field.typeText("Night Drive\r")

        // Assert
        XCTAssertTrue(
            songs.staticTexts["Night Drive"].appears(within: 10), "renamed from the Song menu")
    }
}
