import XCTest

/// Lesson days: marked from the calendar, an open day or the Session menu,
/// and rated on their day in the journal.
final class LessonDayUITests: UITestCase {
    /// A lesson marked from the calendar is rated on its day in the
    /// journal, never after practice; along the way, marking it moves no
    /// row of the calendar, nor its caption under them, and the page
    /// passes the audit.
    @MainActor
    func testALessonIsRatedOnItsDayNotAfterPractice() throws {
        // Arrange: mark today a lesson day in the journal
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Journal"].click()
        let today = Date.now.formatted(.dateTime.month(.wide).day())
        let cell = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Today, \(today):")
        ).firstMatch
        XCTAssertTrue(cell.appears(within: 10))
        let caption = app.staticTexts.matching(
            NSPredicate(
                format: "label BEGINSWITH %@ OR value BEGINSWITH %@", "Click a day with practice",
                "Click a day with practice")
        ).firstMatch
        let captionBefore = caption.frame
        cell.rightClick()
        app.menuItems["Mark as Lesson Day"].click()
        let marked = cell.satisfies(within: 5) { $0.label.hasSuffix("lesson day") }
        let captionMarked = caption.frame

        // Act: practice Song A and finish, then open the day
        app.outlines["Songs"].staticTexts["Today"].click()
        app.buttons["Song to work on today: none chosen"].click()
        app.sheets.staticTexts["Song A"].click()
        app.sheets.buttons["Done"].click()
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        app.finishSession()
        let asksOnce = app.sheets.staticTexts["How did Song A feel?"].exists
        let asksAboutTheLesson = app.sheets.staticTexts["How was the lesson?"].exists
        app.sheets.radioButtons["About Right"].click()
        app.sheets.buttons["Done"].click()
        app.outlines["Songs"].staticTexts["Journal"].click()
        XCTAssertTrue(app.buttons["Expand All"].appears(within: 10))
        app.buttons["Expand All"].click()
        let tooEasy = app.radioButtons["Too Easy"]
        XCTAssertTrue(tooEasy.appears(within: 5))
        tooEasy.click()

        // Assert: one question after practice, the song's; the lesson is
        // rated on its day, which says so
        XCTAssertTrue(marked, "the day is marked a lesson day")
        XCTAssertEqual(
            captionMarked, captionBefore, "marking a lesson day moves no row of the calendar")
        XCTAssertTrue(asksOnce)
        XCTAssertFalse(asksAboutTheLesson)
        let rated = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "label == %@ OR value == %@", "Lesson felt too easy.",
                "Lesson felt too easy.")
        ).firstMatch
        XCTAssertTrue(rated.appears(within: 5))
        try app.auditAccessibility()
    }

    @MainActor
    func testAnOpenDayIsMarkedAsALessonDay() throws {
        // Arrange: one finished session today, its day open in the journal
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        app.startSession()
        app.finishSession()
        app.sheets.buttons["Done"].click()
        app.outlines["Songs"].staticTexts["Journal"].click()
        XCTAssertTrue(app.buttons["Expand All"].appears(within: 10))
        app.buttons["Expand All"].click()
        let mark = app.buttons["Mark as Lesson Day"]
        XCTAssertTrue(mark.appears(within: 5))

        // Act
        mark.click()

        // Assert: the day is a lesson day, and can be unmarked
        let today = Date.now.formatted(.dateTime.month(.wide).day())
        let cell = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Today, \(today):")
        ).firstMatch
        XCTAssertTrue(app.buttons["Unmark Lesson Day"].appears(within: 5))
        XCTAssertTrue(cell.label.hasSuffix("lesson day"), cell.label)
    }

    @MainActor
    func testTheSessionMenuMarksTodayAsALessonDay() throws {
        // Arrange: Today
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))

        // Act
        app.menuBars.menuBarItems["Session"].click()
        app.menuItems["Mark Today as a Lesson Day"].click()

        // Assert: the week shows today's lesson, and the menu can undo it
        let weekday = Date.now.formatted(.dateTime.weekday(.wide))
        let day = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "value BEGINSWITH %@ AND value ENDSWITH %@", "\(weekday), today:",
                "lesson day"))
        XCTAssertTrue(day.firstMatch.appears(within: 5))
        app.menuBars.menuBarItems["Session"].click()
        XCTAssertTrue(app.menuItems["Unmark Today as a Lesson Day"].exists)
        app.typeKey(.escape, modifierFlags: [])
    }
}
