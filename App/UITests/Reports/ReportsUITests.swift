import XCTest

final class ReportsUITests: UITestCase {
    /// The sheet opens from File, asking which days. Days with no
    /// practice make no report, and the sheet says so, where it used to
    /// save an empty one: when days can be shared is DaysToShareTests';
    /// the sheet saying so and turning Share and Save off is the glue.
    @MainActor
    func testSharingAReportAsksWhichDaysAndPassesTheAudit() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.windows.firstMatch.appears(within: 10))

        // Act
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()

        // Assert: which days, the dates they span, and with no practice in
        // them nothing to share (how the days are counted is
        // ReportDaysTests'; the sheet saying it is the glue)
        XCTAssertTrue(app.sheets.staticTexts["Share Practice Report"].appears(within: 5))
        XCTAssertTrue(app.sheets.radioButtons["Last 7 Days"].exists)
        XCTAssertEqual(app.sheets.radioButtons["Last 7 Days"].value as? Int, 1)
        let span = NSPredicate(
            format: "label ENDSWITH %@ OR value ENDSWITH %@", " to today (7 days)",
            " to today (7 days)")
        XCTAssertTrue(app.sheets.staticTexts.matching(span).firstMatch.exists, "the days' dates")
        let note = "No practice or recordings in these days yet, so there's nothing to share."
        XCTAssertTrue(
            app.sheets.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", note, note)
            ).firstMatch.appears(within: 5))
        XCTAssertFalse(app.sheets.buttons["Save Report…"].isEnabled)
        XCTAssertFalse(app.sheets.buttons["Share…"].isEnabled)
        try app.auditAccessibility()
        app.sheets.buttons["Cancel"].click()
        XCTAssertTrue(app.menuBars.menuBarItems["File"].exists)
    }

    @MainActor
    func testARecordedTakeGoesAlongOnlyWhenIncluded() throws {
        // Arrange: a take of Song A, recorded today
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.outlines["Songs"].staticTexts["Song A"].click()
        app.recordTheSongToItsEnd()

        // Act
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()

        // Assert: the take is offered, on, as the person's own choice
        let include = app.sheets.checkBoxes["Include my recordings (1 take)"]
        XCTAssertTrue(include.appears(within: 5))
        XCTAssertEqual(include.value as? Int, 1)
        XCTAssertTrue(app.sheets.buttons["Save Report…"].isEnabled)

        // Act: leave it out, with no practice in the days
        include.click()

        // Assert: nothing to send, and the sheet says what would send it
        // (when there's nothing is DaysToShareTests')
        let said =
            "There's no practice in these days, only your recordings. Select “Include my recordings” above to share them."
        XCTAssertTrue(
            app.sheets.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", said, said)
            ).firstMatch.appears(within: 5), said)
        XCTAssertFalse(app.sheets.buttons["Save Report…"].isEnabled)
        XCTAssertFalse(app.sheets.buttons["Share…"].isEnabled)
        app.sheets.buttons["Cancel"].click()
    }

    /// A take is the practicing person's alone: someone else chosen
    /// neither sees it with the song nor shares it in their report, and
    /// its own person's report still offers it. Whose takes are listed is
    /// TakeRecordTests'; the player recording as the person practicing,
    /// and the sheet reading theirs alone, are the glue.
    @MainActor
    func testAReportSharesOnlyThePracticingPersonsTakes() throws {
        // Arrange: Alex records a take of Song A today
        let app = FixtureLibrary(songs: ["Song A"], people: ["Alex"]).launch()
        let menu = personMenu(in: app)
        waitUntil(menu, reads: "Who's practicing: Alex")
        app.outlines["Songs"].staticTexts["Song A"].click()
        app.recordTheSongToItsEnd()
        let take = app.checkBoxes.matching(NSPredicate(format: "label BEGINSWITH 'Take 1, from '"))
            .firstMatch
        XCTAssertTrue(take.appears(within: 5), "Alex's take is listed")
        let first = NSFullUserName().split(separator: " ").first.map(String.init) ?? "Me"

        // Act: the first person chosen, and their report
        menu.click()
        app.popovers.buttons[first].click()
        waitUntil(menu, reads: "Who's practicing: \(first)")
        XCTAssertTrue(app.buttons["Record"].appears(within: 10), "the song opens for them")
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()

        // Assert: nothing of Alex's to share, nor listed with the song
        let nothing = "No practice or recordings in these days yet, so there's nothing to share."
        XCTAssertTrue(
            app.sheets.staticTexts.matching(
                NSPredicate(format: "label == %@ OR value == %@", nothing, nothing)
            ).firstMatch.appears(within: 5), "the first person's report has nothing to share")
        XCTAssertFalse(app.sheets.checkBoxes["Include my recordings (1 take)"].exists)
        XCTAssertFalse(take.exists, "Alex's take isn't listed for the first person")

        // Act: Alex chosen again, and Alex's report
        app.sheets.buttons["Cancel"].click()
        menu.click()
        app.popovers.buttons["Alex"].click()
        waitUntil(menu, reads: "Who's practicing: Alex")
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()

        // Assert: Alex's own take is offered
        XCTAssertTrue(
            app.sheets.checkBoxes["Include my recordings (1 take)"].appears(within: 5),
            "Alex's report offers Alex's take")
        app.sheets.buttons["Cancel"].click()
    }

    /// Along the way: the sheet passes the audit with the days to
    /// choose, and a last day stepped back past the first is kept where
    /// it was put, not snapped to the first.
    @MainActor
    func testAReportCanCoverDaysThePersonChooses() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.windows.firstMatch.appears(within: 10))
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()
        XCTAssertTrue(app.sheets.radioButtons["Days I Choose"].appears(within: 5))

        // Act
        app.sheets.radioButtons["Days I Choose"].click()

        // Assert: the first and last day to choose
        let from = app.sheets.datePickers["From"]
        let to = app.sheets.datePickers["To"]
        XCTAssertTrue(from.appears(within: 5), "the first day to choose")
        XCTAssertTrue(to.exists, "the last day to choose")
        try app.auditAccessibility()

        // Act: the last day, today, stepped back seven times, past the
        // first, six days back
        let first = String(describing: from.value)
        let today = String(describing: to.value)
        to.click()
        for _ in 0..<7 { app.typeKey(.downArrow, modifierFlags: []) }

        // Assert: moved, and kept there, not snapped to the first
        let kept = to.satisfies(within: 5) {
            let last = String(describing: $0.value)
            return last != today && last != first
        }
        XCTAssertTrue(
            kept,
            "the last day stepped past the first, not snapped to it: \(String(describing: to.value)), from \(today), the first \(first)"
        )
        app.sheets.buttons["Cancel"].click()
    }

    /// Weeks of noted days leave the sheet's buttons on the screen: a
    /// switch a day, unscrolled, put Save Report… below a laptop's. And the
    /// sheet passes the audit with its notes listed, as the others audit it
    /// without them.
    @MainActor
    func testWeeksOfNotesLeaveTheButtonsOnTheScreen() throws {
        // Arrange: a note on each of the 20 days before today
        let app = FixtureLibrary(songs: ["Song A"], notedDays: 20).launch()
        XCTAssertTrue(app.windows.firstMatch.appears(within: 10))
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()
        XCTAssertTrue(app.sheets.radioButtons["Last 30 Days"].appears(within: 5))

        // Act
        app.sheets.radioButtons["Last 30 Days"].click()

        // Assert: the 30 days' dates, the first day's note in sight, and
        // the buttons on the screen
        let span = NSPredicate(
            format: "label ENDSWITH %@ OR value ENDSWITH %@", " to today (30 days)",
            " to today (30 days)")
        XCTAssertTrue(app.sheets.staticTexts.matching(span).firstMatch.appears(within: 5))
        let firstNote = app.sheets.checkBoxes.matching(
            NSPredicate(format: "label CONTAINS 'Day 1:'")
        ).firstMatch
        XCTAssertTrue(firstNote.appears(within: 5), "the first day's note is listed")
        XCTAssertTrue(firstNote.isHittable, "the first day's note is in sight")
        let save = app.sheets.buttons["Save Report…"]
        XCTAssertTrue(save.satisfies(within: 5) { $0.isHittable }, "Save Report… is on the screen")
        XCTAssertTrue(app.sheets.buttons["Cancel"].isHittable, "Cancel is on the screen")
        try app.auditAccessibility()
        app.sheets.buttons["Cancel"].click()
    }

    /// A day's notes show what they say, so the person knows which to keep
    /// private without remembering each by date, and its switch is in
    /// sight, not a sliver of it; and Share… opens the system's share menu
    /// on the report. Which notes are read is DaysToShareTests'; the sheet
    /// showing them is the glue.
    @MainActor
    func testAReportCanBeSharedThroughTheShareMenu() throws {
        // Arrange: a session today with a note
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession()
        app.finishSession()
        app.sheets.buttons["Add a Note…"].click()
        XCTAssertTrue(app.sheets.textFields.firstMatch.appears(within: 5))
        app.typeText("Chorus change still slow")
        app.sheets.buttons["Done"].click()

        // Act: open
        app.menuBars.menuBarItems["File"].click()
        app.menuItems["Share Practice Report…"].click()

        // Assert: the note, saying what it says, to keep private or not
        let note = app.sheets.checkBoxes.matching(
            NSPredicate(format: "label CONTAINS 'Chorus change still slow'")
        ).firstMatch
        XCTAssertTrue(note.appears(within: 5))
        XCTAssertTrue(note.isHittable, "the note is in sight, not a sliver of it")
        let share = app.sheets.buttons["Share…"]
        XCTAssertTrue(share.isEnabled)
        // AppKit's own name for the share picker's popover. Not any menu:
        // the menu bar's are always there.
        let shareMenu = app.sheets.popovers["ShareSheet.Popover"]
        XCTAssertFalse(shareMenu.exists)

        // Act: share
        share.click()

        // Assert: the system's share menu opens beside it
        XCTAssertTrue(shareMenu.appears(within: 10))
    }
}
