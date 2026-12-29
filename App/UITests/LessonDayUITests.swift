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
                format: "label BEGINSWITH %@ OR value BEGINSWITH %@",
                "Click a day, up to today, to open it", "Click a day, up to today, to open it")
        ).firstMatch
        let captionBefore = caption.frame
        cell.rightClick()
        app.menuItems["Mark as Lesson Day"].click()
        let marked = cell.satisfies(within: 5) { $0.label.hasSuffix(Self.lessonDay) }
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
        // Down the page only: sideways the calendar moves with the scroll
        // bar, which comes or goes as the lesson day's row below changes
        // the page's height.
        XCTAssertEqual(
            captionMarked.minY, captionBefore.minY, accuracy: 0.5,
            "marking a lesson day moves no row of the calendar")
        XCTAssertEqual(captionMarked.height, captionBefore.height, accuracy: 0.5)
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

    /// A day without practice opens from the calendar, as a day with
    /// practice does, to Mark as Lesson Day, and once marked asks how the
    /// lesson went; the page passes the audit with it open.
    @MainActor
    func testADayWithoutPracticeOpensToMarkItALessonDay() throws {
        // Arrange: the Journal, on yesterday's month
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Journal"].click()
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now
        if !Calendar.current.isDate(yesterday, equalTo: .now, toGranularity: .month) {
            XCTAssertTrue(app.buttons["Previous Month"].appears(within: 10))
            app.buttons["Previous Month"].click()
        }
        let cell = app.buttons.matching(
            NSPredicate(
                format: "label BEGINSWITH %@",
                "\(yesterday.formatted(.dateTime.month(.wide).day())):")
        ).element(boundBy: 0)
        XCTAssertTrue(cell.appears(within: 10), "yesterday is on the calendar")

        // Act: open it
        cell.click()

        // Assert: open, to mark
        let mark = app.buttons["Mark as Lesson Day"]
        XCTAssertTrue(mark.appears(within: 5), "the day opens to Mark as Lesson Day")

        // Act: mark it
        mark.click()

        // Assert: marked, asking how the lesson went
        XCTAssertTrue(
            cell.satisfies(within: 5) { $0.label.hasSuffix(Self.lessonDay) },
            "the day is a lesson day, which counts as a full day")
        XCTAssertTrue(
            app.staticTexts["How was the lesson?"].appears(within: 5),
            "it asks how the lesson went")
        XCTAssertTrue(app.buttons["Unmark Lesson Day"].exists, "it can be unmarked")
        try app.auditAccessibility()
    }

    /// A day without practice opened from the calendar, below a month of
    /// practice, comes into view at once, its Mark as Lesson Day in sight
    /// before anything scrolls to it.
    @MainActor
    func testAnEmptyDayOpenedBelowAMonthOfPracticeComesIntoView() throws {
        // Arrange: practice on every day since last month's second, the
        // first before it began
        let calendar = Calendar.current
        let thisMonth = try XCTUnwrap(calendar.dateInterval(of: .month, for: .now)?.start)
        let lastMonth = try XCTUnwrap(calendar.date(byAdding: .month, value: -1, to: thisMonth))
        let today = calendar.startOfDay(for: .now)
        let daysSince = try XCTUnwrap(
            calendar.dateComponents([.day], from: lastMonth, to: today).day)
        let app = FixtureLibrary(songs: ["Song A"], notedDays: daysSince - 1).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Journal"].click()
        XCTAssertTrue(app.buttons["Previous Month"].appears(within: 10))
        app.buttons["Previous Month"].click()
        let first = app.buttons.matching(
            NSPredicate(
                format: "label BEGINSWITH %@",
                "\(lastMonth.formatted(.dateTime.month(.wide).day())): before you started")
        ).element(boundBy: 0)
        XCTAssertTrue(first.appears(within: 10), "last month's first, before practice began")
        let page = app.scrollViews.containing(
            NSPredicate(format: "label == %@", "Previous Month")
        ).element(boundBy: 0)

        // Act
        first.click()

        // Assert: in sight, before anything scrolls to it
        let mark = app.buttons["Mark as Lesson Day"]
        XCTAssertTrue(mark.appears(within: 5), "the day opens to Mark as Lesson Day")
        XCTAssertTrue(
            eventually(within: 3, for: "Mark as Lesson Day in sight") {
                page.frame.contains(mark.frame) && mark.isHittable
            }, "the opened day comes into view")
    }

    /// A day without practice opened from the calendar is listed under
    /// the empty month's words, which stay with their Start button until
    /// a day is marked; closed, it leaves the list, and the list forgets
    /// what was opened as the page is left.
    @MainActor
    func testAnEmptyDayOpenedLeavesTheListAsItClosesOrThePageIsLeft() throws {
        // Arrange: the Journal of an empty month
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Journal"].click()
        let today = app.buttons.matching(
            NSPredicate(
                format: "label BEGINSWITH %@",
                "Today, \(Date.now.formatted(.dateTime.month(.wide).day())):")
        ).firstMatch
        XCTAssertTrue(today.appears(within: 10))
        let row = app.staticTexts["No practice yet"]
        let title = app.staticTexts[Date.now.formatted(.dateTime.weekday(.wide).month().day())]

        // Act: open today
        today.click()

        // Assert: listed, under the empty month's words
        XCTAssertTrue(row.appears(within: 5), "today opens, with no practice yet")
        let emptyMonth = "No practice this month yet. Sessions you finish appear here."
        XCTAssertTrue(app.staticTexts[emptyMonth].exists, "the empty month's words stay")
        XCTAssertTrue(app.buttons["Start Today's Session"].exists, "so does its Start button")

        // Act: close it
        title.click()

        // Assert: gone from the list
        XCTAssertTrue(row.disappears(within: 5), "closed, the day leaves the list")

        // Act: open it, then leave the page and come back
        today.click()
        XCTAssertTrue(row.appears(within: 5), "today opens again")
        app.outlines["Songs"].staticTexts["Today"].click()
        XCTAssertTrue(app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Journal"].click()

        // Assert: forgotten
        XCTAssertTrue(today.appears(within: 10), "the Journal again")
        XCTAssertFalse(row.exists, "the day opened before is no longer listed")
    }

    /// A day still to come can't be marked a lesson day: no lesson was had
    /// on it yet.
    @MainActor
    func testADayToComeCantBeMarkedALessonDay() throws {
        // Arrange: next month's first in the Journal
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(app.outlines["Songs"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Journal"].click()
        XCTAssertTrue(app.buttons["Next Month"].appears(within: 10))
        app.buttons["Next Month"].click()
        let toCome = app.buttons.matching(
            NSPredicate(
                format: "label BEGINSWITH %@",
                "\(Self.firstOfNextMonth.formatted(.dateTime.month(.wide).day())):")
        ).element(boundBy: 0)
        XCTAssertTrue(toCome.appears(within: 10), "next month's first")

        // Act
        toCome.rightClick()

        // Assert
        let mark = app.menuItems["Mark as Lesson Day"]
        XCTAssertTrue(mark.appears(within: 5), "its menu shows")
        XCTAssertFalse(mark.isEnabled, "a day to come can't be marked a lesson day")
        app.typeKey(.escape, modifierFlags: [])
    }

    /// How a calendar day without practice that is a lesson day ends,
    /// as VoiceOver reads it: counted as a full day, as the row says.
    private static let lessonDay = ": lesson day, counts as a full day"

    /// The first of the month after this one.
    private static var firstOfNextMonth: Date {
        let calendar = Calendar.current
        let thisMonth = calendar.dateInterval(of: .month, for: .now)?.start ?? .now
        return calendar.date(byAdding: .month, value: 1, to: thisMonth) ?? .now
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
        XCTAssertTrue(
            cell.label.hasSuffix(": short practice, lesson day, counts as a full day"), cell.label)
    }

    /// Unmark Lesson Day on a day without practice leaves its row, with
    /// Mark as Lesson Day under the pointer, so a click made by mistake
    /// is put right where it was made.
    @MainActor
    func testUnmarkingADayWithoutPracticeKeepsItsRow() throws {
        // Arrange: today marked from the Session menu, opened from the
        // Journal's calendar, which brings its row into view
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.menuBars.menuBarItems["Session"].click()
        app.menuItems["Mark Today as a Lesson Day"].click()
        app.outlines["Songs"].staticTexts["Journal"].click()
        let today = app.buttons.matching(
            NSPredicate(
                format: "label BEGINSWITH %@",
                "Today, \(Date.now.formatted(.dateTime.month(.wide).day())):")
        ).firstMatch
        XCTAssertTrue(today.appears(within: 10), "today is on the calendar")
        today.click()
        let title = app.staticTexts[Date.now.formatted(.dateTime.weekday(.wide).month().day())]
        let unmark = app.buttons["Unmark Lesson Day"]
        XCTAssertTrue(unmark.appears(within: 5), "its row opens")

        // Act
        unmark.click()

        // Assert: the row stays, to mark it again
        XCTAssertTrue(
            app.buttons["Mark as Lesson Day"].appears(within: 5), "Mark as Lesson Day, in place")
        XCTAssertTrue(title.exists, "the row stays")
    }

    /// A lesson day in a month without practice takes the month's words
    /// away, as the day counts as a full one, but keeps Start Today's
    /// Session: who marked a lesson is about to practice.
    @MainActor
    func testALessonDayInAnEmptyMonthKeepsStartTodaysSession() throws {
        // Arrange: Today, in a month without practice
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))

        // Act: mark today a lesson day, then open the Journal
        app.menuBars.menuBarItems["Session"].click()
        app.menuItems["Mark Today as a Lesson Day"].click()
        app.outlines["Songs"].staticTexts["Journal"].click()

        // Assert
        XCTAssertTrue(
            app.buttons["Start Today's Session"].appears(within: 10), "Start stays")
        XCTAssertFalse(
            app.staticTexts["No practice this month yet. Sessions you finish appear here."].exists,
            "the month has a full day, so its words go")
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
