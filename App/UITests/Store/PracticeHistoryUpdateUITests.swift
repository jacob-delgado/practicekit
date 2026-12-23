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
    /// history out of date, Today says the first update failed, and Try
    /// Again, by its key, begins it again. Along the way, Progress and the
    /// report sheet wait as well, and once it is let go on, Progress shows
    /// itself and Today offers Start Session. The audit runs on each
    /// state.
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
        XCTAssertTrue(app.buttons["Try Again"].exists, "Today offers Try Again")
        XCTAssertFalse(app.buttons["Start Session"].exists, "Start waits for the update")
        try app.auditAccessibility()

        // Act: Try Again, by its key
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

        // Act: the report
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()

        // Assert: it waits too
        let sheet = app.sheets.firstMatch
        XCTAssertTrue(sheet.appears(within: 5), "the report's sheet opens")
        XCTAssertTrue(
            Self.text("Updating Your Practice History…", in: sheet).appears(within: 5),
            "the report waits for the update")

        // Act: cancel the report, then let the update go on
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(sheet.disappears(within: 5), "Cancel closes the report's sheet")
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
