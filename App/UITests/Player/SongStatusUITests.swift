import XCTest

final class SongStatusUITests: UITestCase {
    /// A reviewer's suggestion accepted on Today moves the song in the
    /// sidebar, as setting its status does: the journal says every status
    /// change, whatever made it, and every window reads it. The only check
    /// of `OpenJournal`'s glue into the journal's announcement.
    @MainActor
    func testASuggestedStatusAcceptedMovesTheSongInTheSidebar() throws {
        // Arrange: Ms. Lee marks Song A Able to Play
        var library = FixtureLibrary(songs: ["Song A", "Song B"])
        library.suggestedAbleToPlay = "Song A"
        let app = library.launch()
        let sidebar = app.outlines["Songs"]
        XCTAssertTrue(sidebar.staticTexts["Song A"].appears(within: 10))
        let accept = app.buttons["Accept: Ms. Lee marks Song A as Able to Play"]
        XCTAssertTrue(accept.appears(within: 10), "Today asks")
        XCTAssertFalse(sidebar.staticTexts["Able to Play"].exists, "no song is Able to Play yet")

        // Act
        accept.click()

        // Assert: the window's own sidebar holds it there
        XCTAssertTrue(
            sidebar.staticTexts["Able to Play"].appears(within: 5), "accepting moves the song")
        XCTAssertFalse(accept.exists, "answered")
    }

    /// Along the way, the only check of File › Song Status, the row's
    /// menu's in the menu bar, as the HIG asks: it sets the status of the
    /// song chosen through `SongStatusModel.set`, as the row's does; and,
    /// with Settings in front, it stays in File dimmed, as Add to Setlist
    /// and Rename Song… do, rather than leave the menu's shape changed.
    @MainActor
    func testASongMovesToTheGroupChosenForIt() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A", "Song B"]).launch()
        let sidebar = app.outlines["Songs"]
        XCTAssertTrue(sidebar.staticTexts["Song A"].appears(within: 10))

        // Act: right-click Song A and choose Working On, the row's item,
        // not File's of the same name
        sidebar.staticTexts["Song A"].rightClick()
        sidebar.menuItems["Working On"].click()

        // Assert: a Working On group now holds it
        XCTAssertTrue(sidebar.staticTexts["Working On"].appears(within: 5))

        // Act: Song B chosen, then File › Song Status › Mastered
        sidebar.staticTexts["Song B"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10), "Song B opens")
        app.menuBars.menuBarItems["File"].click()
        app.menuBars.menuItems["Song Status"].hover()
        let fullyLearned = app.menuBars.menuItems["Mastered"]
        XCTAssertTrue(fullyLearned.appears(within: 5), "Song Status opens")
        fullyLearned.click()

        // Assert: the Able to Play group, which holds Mastered too, now
        // holds it
        XCTAssertTrue(
            sidebar.staticTexts["Able to Play"].appears(within: 5), "File › Song Status sets it")

        // Act: Settings in front, then File
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(
            app.windows["com_apple_SwiftUI_Settings_window"].appears(within: 10), "Settings opens")
        app.menuBars.menuBarItems["File"].click()

        // Assert: the song's items there, dimmed
        for item in ["Add to Setlist", "Song Status", "Rename Song…"] {
            let menuItem = app.menuBars.menuItems[item]
            XCTAssertTrue(menuItem.appears(within: 5), "File keeps \(item)")
            XCTAssertFalse(menuItem.isEnabled, "\(item) is dimmed over Settings")
        }
        app.typeKey(.escape, modifierFlags: [])
    }

    /// The only check that a status set in one window reaches the other
    /// windows' sidebars (`SongStatusModel.set`'s notice).
    @MainActor
    func testAStatusSetInOneWindowMovesTheSongInTheOther() throws {
        // Arrange: a second window in front of the first
        let app = FixtureLibrary(songs: ["Song A", "Song B"]).launch()
        XCTAssertTrue(app.outlines["Songs"].staticTexts["Song A"].appears(within: 10))
        let (front, back) = openSecondWindow(in: app)
        let frontSidebar = front.outlines["Songs"]
        XCTAssertTrue(frontSidebar.staticTexts["Song A"].appears(within: 10))

        // Act: Working On, from Song A's row in the front window
        frontSidebar.staticTexts["Song A"].rightClick()
        frontSidebar.menuItems["Working On"].click()

        // Assert: both windows group it
        XCTAssertTrue(
            frontSidebar.staticTexts["Working On"].appears(within: 5), "the front window groups it")
        XCTAssertTrue(
            back.outlines["Songs"].staticTexts["Working On"].appears(within: 5),
            "so does the window behind")
    }

    @MainActor
    func testThePlayerSetsTheStatusAndShowsTimeOnTheSong() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        XCTAssertTrue(app.buttons["Play"].appears(within: 10))

        // Act
        app.radioButtons["Mastered"].click()

        // Assert
        XCTAssertTrue(app.outlines["Songs"].staticTexts["Able to Play"].appears(within: 5))
        XCTAssertTrue(app.staticTexts["0 min practiced, 0 min just playing"].exists)
        // And when it got there, as the song's status line says it
        let today = Date.now.formatted(.dateTime.month(.wide).day())
        let reached = app.staticTexts.matching(
            NSPredicate(
                format: "label == %@ OR value == %@", "Mastered \(today)", "Mastered \(today)"))
        XCTAssertTrue(reached.firstMatch.appears(within: 5))
    }

    /// The only check of the app telling a change the journal refused as
    /// invalid from its other failures (`OpenLibrary`'s `journalFailure`,
    /// whose rule `JournalProblemsTests` pins): the first status set is
    /// refused, which the window says without Try Again, as trying again
    /// can't help; Dismiss puts it away, and Quit asks nothing of it.
    @MainActor
    func testAStatusTheJournalRefusesIsSaidWithoutTryAgain() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.journal = .statusRefused
        let app = library.launch()
        let sidebar = app.outlines["Songs"]
        XCTAssertTrue(sidebar.staticTexts["Song A"].appears(within: 10))

        // Act: Working On, refused
        sidebar.staticTexts["Song A"].rightClick()
        sidebar.menuItems["Working On"].click()

        // Assert: said without Try Again, the song where it was
        let banner = app.descendants(matching: .any)["Library problem"]
        let refused = "Couldn't save Song A's status, and trying again won't help."
        XCTAssertTrue(
            banner.staticTexts.matching(
                NSPredicate(
                    format: "label BEGINSWITH %@ OR value BEGINSWITH %@", refused, refused)
            ).firstMatch.appears(within: 5), "the window says the change wasn't saved")
        XCTAssertFalse(banner.buttons["Try Again"].exists, "Try Again can't help")
        XCTAssertFalse(sidebar.staticTexts["Working On"].exists, "the song's group is as it was")

        // Act: Dismiss
        banner.buttons["Dismiss"].click()

        // Assert: put away
        XCTAssertTrue(banner.disappears(within: 5), "Dismiss puts it away")

        // Act: Quit
        app.typeKey("q", modifierFlags: .command)

        // Assert: it quits, asking nothing
        XCTAssertTrue(
            eventually(within: 10, for: "the app to quit") { app.state == .notRunning },
            "nothing can save the refused change, so Quit asks nothing")
    }
}
