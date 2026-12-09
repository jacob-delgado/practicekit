import XCTest

/// Today's "This week": full, short and rest days told apart, today
/// marked, and a key to the marks.
final class WeekUITests: XCTestCase {
    @MainActor
    func testAQuickSessionMakesTodayAShortPracticeDay() throws {
        // Arrange
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        XCTAssertTrue(
            app.staticTexts["How long do you plan to practice?"].waitForExistence(timeout: 10))
        let weekday = Date.now.formatted(.dateTime.weekday(.wide))
        let notYet = app.staticTexts["\(weekday), today: not yet"]
        XCTAssertTrue(notYet.exists, "today starts as not yet practiced")

        // Act: a session of a few seconds
        app.chooseSong("Song A")
        app.descendants(matching: .any)["5 min"].firstMatch.click()
        app.toolbars.buttons["Start Session"].click()
        app.finishSession()
        app.sheets.buttons["Done"].click()

        // Assert: under ten minutes, so a short day
        XCTAssertTrue(
            app.staticTexts["\(weekday), today: a short practice day"].waitForExistence(
                timeout: 10))
    }

    @MainActor
    func testTheWeekSaysWhatItsMarksMean() throws {
        // Act
        let app = FixtureLibrary(songs: ["Song A"]).launch()

        // Assert: every mark in words, today's too
        let key = app.groups["Key to the week"]
        XCTAssertTrue(key.waitForExistence(timeout: 10))
        for meaning in [
            "Full day", "Short day", "Rest day", "To come", "Lesson day", "Today",
            "A full day is 10 minutes or more, or a lesson.",
        ] {
            XCTAssertTrue(key.staticTexts[meaning].exists, "\(meaning) is in the key")
        }
        try app.auditAccessibility()
    }

    @MainActor
    func testDaysBeforeTheFirstPracticeAreBlank() throws {
        // Arrange
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        guard let week = calendar.dateInterval(of: .weekOfYear, for: today), week.start < today,
            let yesterday = calendar.date(byAdding: .day, value: -1, to: today)
        else { throw XCTSkip("Today starts the week: no day of it before today.") }
        let weekday = yesterday.formatted(.dateTime.weekday(.wide))

        // Act
        let app = FixtureLibrary(songs: ["Song A"]).launch()

        // Assert: yesterday, before any practice, isn't a missed day
        XCTAssertTrue(
            app.staticTexts["\(weekday): before you started"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["\(weekday): a rest day"].exists)
    }
}
