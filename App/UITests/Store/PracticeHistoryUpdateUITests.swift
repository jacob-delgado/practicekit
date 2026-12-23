import XCTest

/// The update of a practice history an earlier build kept
/// (`PracticeHistoryUpdate`): the pages that read it wait, saying how far
/// it has come, or that it failed, with Try Again. The update's rules,
/// what it writes, when a person's reads wait and how a stopped update
/// begins again, are `DerivedFactsRebuildTests`'; this checks the app's
/// glue into them: the update beginning for whoever practices, each
/// waiting page and the report following it, and Try Again.
final class PracticeHistoryUpdateUITests: UITestCase {
    /// The only check of the update's glue: launched with Sam's practice
    /// history out of date, Today says the first update failed and that
    /// songs still play, and Try Again, by its key, begins it again; once
    /// that fails too, Today says trying again didn't work, and Try Again
    /// begins it once more. Along the way, Progress waits as well, and
    /// once it is let go on, Progress shows itself and Today offers Start
    /// Session. The audit runs on each state. A UI test's build can't
    /// update itself, so Check for Updates… isn't offered: its preview
    /// shows it. The report sheet's states are the next test's.
    @MainActor
    func testAnOutOfDatePracticeHistoryIsUpdatedBeforeItsPagesShow() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.journal = .practiceHistoryOutOfDate

        // Act
        let app = library.launch()

        // Assert: Today, the first update failed
        let failed = Self.text("Can't Update Your Practice History", in: app)
        XCTAssertTrue(failed.appears(within: 10), "Today says the update failed")
        XCTAssertTrue(
            Self.text(Self.nothingLost + " Click Try Again.", in: app).exists,
            "Today says nothing is lost, songs still play, and to try again")
        XCTAssertTrue(app.buttons["Try Again"].exists, "Today offers Try Again")
        XCTAssertFalse(app.buttons["Start Session"].exists, "Start waits for the update")
        try app.auditAccessibility()

        // Act: Try Again, by its key, which fails too
        app.typeKey(.return, modifierFlags: [])

        // Assert: Today says trying again didn't work
        let triedAgain =
            "Trying again didn't work. Installing the newest PracticeKit may fix it. "
            + Self.nothingLost
        XCTAssertTrue(
            Self.text(triedAgain, in: app).appears(within: 10),
            "Today says trying again didn't work, and that a newer PracticeKit may fix it")
        XCTAssertTrue(app.buttons["Try Again"].exists, "Today offers Try Again again")
        XCTAssertFalse(
            app.buttons["Check for Updates…"].exists,
            "a build that can't update itself offers no Check for Updates")
        try app.auditAccessibility()

        // Act: Try Again once more, by its key
        app.typeKey(.return, modifierFlags: [])

        // Assert: updating, held until the test lets it go on
        let updating = Self.text("Updating Your Practice History…", in: app)
        XCTAssertTrue(updating.appears(within: 5), "Today says the update is under way")
        XCTAssertTrue(failed.disappears(within: 5), "the failure goes")
        XCTAssertTrue(app.progressIndicators.firstMatch.exists, "a bar shows how far it has come")
        try app.auditAccessibility()

        // Act: Progress
        app.outlines["Songs"].staticTexts["Progress"].click()

        // Assert: it waits too
        XCTAssertTrue(app.windows["Progress"].appears(within: 5), "the window shows Progress")
        XCTAssertTrue(updating.exists, "Progress waits for the update")

        // Act: let the update go on
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Let the Practice History Update"].click()

        // Assert: Progress shows itself
        XCTAssertTrue(updating.disappears(within: 10), "the update ends")
        XCTAssertTrue(
            app.staticTexts["No Practice Yet"].appears(within: 5), "Progress shows itself")

        // Act: Today
        app.outlines["Songs"].staticTexts["Today"].click()

        // Assert: Today shows itself, Start Session with it
        XCTAssertTrue(
            app.buttons["Start Session"].firstMatch.appears(within: 5),
            "Today offers Start Session once the update ends")
    }

    /// The report sheet waits for the update as Today does, showing its
    /// page (`PracticeHistoryUpdateView`), and this checks the sheet's own
    /// glue: its keys. Opened once the update failed, it says so, with Try
    /// Again and Cancel; Try Again, by Return, begins it again, and once
    /// that fails too, the sheet says trying again didn't work, with no
    /// Check for Updates in a UI test's build; Return once more begins it
    /// again, and the sheet says it is under way. Escape cancels the
    /// sheet. The audit runs on each state.
    @MainActor
    func testTheReportSheetWaitsForTheUpdateAndTriesAgainByReturn() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.journal = .practiceHistoryOutOfDate
        let app = library.launch()
        let failed = "Can't Update Your Practice History"
        XCTAssertTrue(Self.text(failed, in: app).appears(within: 10), "Today says it failed")
        let sheet = app.sheets.firstMatch

        // Act: the report
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()

        // Assert: it says the update failed too, with Try Again and Cancel
        XCTAssertTrue(sheet.appears(within: 5), "the report's sheet opens")
        XCTAssertTrue(Self.text(failed, in: sheet).appears(within: 5), "the sheet says it failed")
        XCTAssertTrue(sheet.buttons["Try Again"].exists, "the sheet offers Try Again")
        XCTAssertTrue(sheet.buttons["Cancel"].exists, "the sheet offers Cancel")
        try app.auditAccessibility()

        // Act: Try Again, by Return, which fails too
        app.typeKey(.return, modifierFlags: [])

        // Assert: the sheet says trying again didn't work
        let triedAgain =
            "Trying again didn't work. Installing the newest PracticeKit may fix it. "
            + Self.nothingLost
        XCTAssertTrue(
            Self.text(triedAgain, in: sheet).appears(within: 10),
            "the sheet says trying again didn't work, and that a newer PracticeKit may fix it")
        XCTAssertFalse(
            sheet.buttons["Check for Updates…"].exists,
            "a build that can't update itself offers no Check for Updates")
        try app.auditAccessibility()

        // Act: Try Again once more, by Return
        app.typeKey(.return, modifierFlags: [])

        // Assert: the sheet waits for the update, held until the test lets it go on
        XCTAssertTrue(
            Self.text("Updating Your Practice History…", in: sheet).appears(within: 5),
            "the report waits for the update")
        try app.auditAccessibility()

        // Act: cancel the sheet, by Escape
        app.typeKey(.escape, modifierFlags: [])

        // Assert: it closes on Today, which waits too
        XCTAssertTrue(sheet.disappears(within: 5), "Escape closes the report's sheet")
        XCTAssertTrue(
            Self.text("Updating Your Practice History…", in: app).exists, "Today waits too")
    }

    /// The glue of a read's wait into the banner (`OpenLibrary.journalFailure`,
    /// whose `.updating` `JournalProblemsTests` pins unsaid): launched
    /// with Sam's practice history out of date and a read that fails
    /// once, Try Again on the banner works while Today says the update
    /// is under way, and reading every page again then says no page
    /// couldn't be read: each waits for the update, as its page does.
    /// Once the update goes on, Today shows itself, Start Session with
    /// it.
    @MainActor
    func testTryAgainWhileThePracticeHistoryUpdatesLeavesThePagesWaiting() throws {
        // Arrange
        var library = FixtureLibrary(songs: ["Song A"])
        library.journal = .practiceHistoryOutOfDateReadFails
        let app = library.launch()
        let updating = Self.text("Updating Your Practice History…", in: app)
        XCTAssertTrue(updating.appears(within: 10), "Today says the update is under way")
        let banner = app.descendants(matching: .any)["Library problem"]
        XCTAssertTrue(banner.appears(within: 5), "the banner says the test's read failed")

        // Act: Try Again, which reads every page again
        banner.buttons["Try Again"].click()

        // Assert: nothing said, and Today still waits
        XCTAssertTrue(banner.disappears(within: 5), "the banner goes, saying nothing")
        XCTAssertTrue(updating.exists, "Today still waits for the update")
        try app.auditAccessibility()

        // Act: let the update go on
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Let the Practice History Update"].click()

        // Assert: Today shows itself, Start Session with it, and nothing said
        XCTAssertTrue(updating.disappears(within: 10), "the update ends")
        XCTAssertTrue(
            app.buttons["Start Session"].firstMatch.appears(within: 5),
            "Today offers Start Session once the update ends")
        XCTAssertFalse(banner.exists, "no page said it couldn't be read")
    }

    /// What a failed update says is safe, and still works.
    private static let nothingLost =
        "Nothing you've practiced is lost, and your songs still play from the sidebar."

    /// The text `words` in `element`, by its label or its value, as macOS
    /// gives a text either.
    @MainActor
    private static func text(_ words: String, in element: XCUIElement) -> XCUIElement {
        // The first bound, not `firstMatch`, which misses a title inside a
        // group carrying the same words (EmptyStateView's).
        element.staticTexts.matching(
            NSPredicate(format: "label == %@ OR value == %@", words, words)
        ).element(boundBy: 0)
    }
}
