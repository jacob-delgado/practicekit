import XCTest

/// The Journal calendar's days are one control the keyboard moves
/// through, as Calendar's month view is (docs/design.md, *Journal*).
final class CalendarKeysUITests: UITestCase {
    /// → a day, ↓ a week, Page Up a month, its month shown and the day
    /// landed on drawn as chosen; Session's Mark as Lesson Day names that
    /// day and marks it, and Return opens it.
    @MainActor
    func testTheArrowKeysMoveThroughTheCalendarsDays() throws {
        // Arrange: the journal open, the calendar's days clicked on their
        // weekdays' row, between any two days
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Journal"].click()
        let days = app.groups[Self.title(of: .now)]
        XCTAssertTrue(days.appears(within: 10), "the calendar's days")
        days.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.02)).click()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let weekOn = calendar.date(byAdding: .day, value: 8, to: today) ?? today
        let landed = calendar.date(byAdding: .month, value: -1, to: weekOn) ?? today

        // Act: a day on, a week on, a month back
        app.typeKey(.rightArrow, modifierFlags: [])
        app.typeKey(.downArrow, modifierFlags: [])
        app.typeKey(.pageUp, modifierFlags: [])

        // Assert: the day landed on is chosen, in its month
        let month = app.staticTexts.matching(
            NSPredicate(
                format: "label == %@ OR value == %@", Self.title(of: landed),
                Self.title(of: landed))
        ).firstMatch
        XCTAssertTrue(month.appears(within: 10), "its month shows")
        let cell = Self.cell(landed, in: app)
        XCTAssertTrue(cell.satisfies(within: 5) { $0.isSelected }, "the day landed on is chosen")
        XCTAssertEqual(
            app.buttons.matching(NSPredicate(format: "selected == true")).count, 1,
            "one day chosen")
        try app.auditAccessibility()

        // Act: Session's Mark as Lesson Day, named for that day
        let name = Self.menuName(of: landed)
        app.menuBars.menuBarItems["Session"].click()
        let mark = app.menuItems["Mark \(name) as a Lesson Day"]
        let named = mark.exists
        mark.click()

        // Assert: that day is marked
        XCTAssertTrue(named, "the item names the day")
        XCTAssertTrue(
            cell.satisfies(within: 5) { $0.label.hasSuffix("lesson day, counts as a full day") },
            cell.label)

        // Act: Return
        let unmark = app.buttons["Unmark Lesson Day"]
        let wasClosed = !unmark.exists
        app.typeKey(.return, modifierFlags: [])

        // Assert: the day opens, to unmark it
        XCTAssertTrue(wasClosed, "its row was closed before Return")
        XCTAssertTrue(unmark.appears(within: 5), "its row opens")
    }

    /// The Journal opens with no day chosen, the days without the
    /// keyboard, so Space and Return stay the page's. Tab from the
    /// sidebar gives them the keyboard, with Keyboard navigation off, as
    /// a Mac starts: → then moves from today, never the sidebar's
    /// selection.
    @MainActor
    func testTabFromTheSidebarGivesTheDaysTheKeys() throws {
        // Arrange
        let app = openJournal()
        let chosenAsItOpens = Self.today(in: app).isSelected
        let tomorrow = Self.day(1, from: .now)

        // Act
        app.typeKey(.tab, modifierFlags: [])
        app.typeKey(.rightArrow, modifierFlags: [])

        // Assert
        XCTAssertFalse(chosenAsItOpens, "no day chosen as the Journal opens")
        XCTAssertTrue(
            Self.cell(tomorrow, in: app).satisfies(within: 5) { $0.isSelected },
            "the day after today is chosen")
        XCTAssertTrue(app.groups["Calendar"].exists, "the Journal still shows")
    }

    /// A click on a day gives the days the keyboard on that day, not
    /// today, where it starts: → then moves from the day clicked.
    @MainActor
    func testAClickOnADayGivesTheDaysTheKeys() throws {
        // Arrange: two days back, in the month before on its first two
        // days
        let app = openJournal()
        let clicked = Self.day(-2, from: .now)
        if !Calendar.current.isDate(clicked, equalTo: .now, toGranularity: .month) {
            app.buttons["Previous Month"].click()
        }
        let cell = Self.cell(clicked, in: app)
        XCTAssertTrue(cell.appears(within: 10), "the day two days back")

        // Act
        cell.click()
        app.typeKey(.rightArrow, modifierFlags: [])

        // Assert
        XCTAssertTrue(
            Self.cell(Self.day(-1, from: .now), in: app).satisfies(within: 5) { $0.isSelected },
            "the day after the one clicked is chosen")
    }

    /// Go › Today in the Calendar, Calendar's ⌘T, shows today's month
    /// with the keyboard on today, from a month away; the calendar's
    /// Today button is beside the month's arrows.
    @MainActor
    func testTodayInTheCalendarShowsTodaysMonth() throws {
        // Arrange: the keyboard on the days, a month back
        let app = openJournal()
        app.typeKey(.tab, modifierFlags: [])
        app.typeKey(.pageUp, modifierFlags: [])
        let monthBack = Self.title(
            of: Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .now)
        XCTAssertTrue(app.groups[monthBack].appears(within: 10), "a month back")

        // Act
        app.typeKey("t", modifierFlags: .command)

        // Assert
        XCTAssertTrue(app.groups[Self.title(of: .now)].appears(within: 10), "today's month")
        let today = Self.today(in: app)
        XCTAssertTrue(today.satisfies(within: 5) { $0.isSelected }, "today is chosen")
        XCTAssertTrue(app.buttons["Today"].exists, "the calendar's Today button")
    }

    /// The app launched, on the Journal, its calendar shown.
    @MainActor
    private func openJournal() -> XCUIApplication {
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].appears(within: 10))
        app.outlines["Songs"].staticTexts["Journal"].click()
        XCTAssertTrue(app.groups[Self.title(of: .now)].appears(within: 10), "the calendar's days")
        return app
    }

    /// The calendar's cell for today.
    @MainActor
    private static func today(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(
            NSPredicate(
                format: "label BEGINSWITH %@",
                "Today, \(Date.now.formatted(.dateTime.month(.wide).day())):")
        ).firstMatch
    }

    /// The start of the day `count` days from `date`.
    private static func day(_ count: Int, from date: Date) -> Date {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: date)
        return calendar.date(byAdding: .day, value: count, to: start) ?? start
    }

    /// The calendar's cell for `day`, a day before today.
    @MainActor
    private static func cell(_ day: Date, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(
            NSPredicate(
                format: "label BEGINSWITH %@", "\(day.formatted(.dateTime.month(.wide).day())):")
        ).firstMatch
    }

    /// The day as Session's Mark as Lesson Day names it: "Dec 9", or
    /// "Dec 9, 2026" in another year than this one, as the day landed on
    /// is from January 1 to about January 23.
    private static func menuName(of day: Date) -> String {
        Calendar.current.isDate(day, equalTo: .now, toGranularity: .year)
            ? day.formatted(.dateTime.month(.abbreviated).day())
            : day.formatted(.dateTime.month(.abbreviated).day().year())
    }

    /// The title of the month `date` is in: "December 2026".
    private static func title(of date: Date) -> String {
        date.formatted(.dateTime.month(.wide).year())
    }
}
