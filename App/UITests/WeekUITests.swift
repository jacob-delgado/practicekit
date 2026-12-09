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
    func testTheKeySaysWhatTheWeeksMarksMean() throws {
        // Arrange: nothing practiced yet, so only today and the days to come
        let app = FixtureLibrary(songs: ["Song A"]).launch()
        let key = app.groups["Key to the week"]
        XCTAssertTrue(key.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["0 of the 5 practice days to aim for"].exists)
        XCTAssertTrue(key.staticTexts["Today"].exists)
        for unseen in ["Full day", "Short day", "Rest day", "Lesson day"] {
            XCTAssertFalse(key.staticTexts[unseen].exists, "no \(unseen) in the week to explain")
        }

        // Act: today marked a lesson day, a full practice day
        app.menuBars.menuBarItems["Session"].click()
        app.menuItems["Mark Today as a Lesson Day"].click()

        // Assert: the marks it shows are in the key, with what makes a day full
        XCTAssertTrue(
            app.staticTexts["1 of the 5 practice days to aim for"].waitForExistence(timeout: 5))
        for meaning in [
            "Full day", "Lesson day", "Today", "A full day is 10 minutes or more, or a lesson.",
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
