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

        // Act: Session's Mark as Lesson Day, named for that day
        let name = landed.formatted(.dateTime.month(.abbreviated).day())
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
        app.typeKey(.return, modifierFlags: [])

        // Assert: the day opens, to unmark it
        XCTAssertTrue(
            app.staticTexts[landed.formatted(.dateTime.weekday(.wide).month().day())]
                .appears(within: 5), "its row opens")
        XCTAssertTrue(app.buttons["Unmark Lesson Day"].exists)
    }

    /// The calendar's cell for `day`, a day before today.
    @MainActor
    private static func cell(_ day: Date, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(
            NSPredicate(
                format: "label BEGINSWITH %@", "\(day.formatted(.dateTime.month(.wide).day())):")
        ).firstMatch
    }

    /// The title of the month `date` is in: "December 2026".
    private static func title(of date: Date) -> String {
        date.formatted(.dateTime.month(.wide).year())
    }
}
