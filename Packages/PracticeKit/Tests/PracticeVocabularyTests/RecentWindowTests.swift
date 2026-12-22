import Foundation
import PracticeVocabulary
import Testing

/// The recent days (docs/design.md, *Coach per step*): 90 whole days ending
/// with today's, whatever the time of day and however the clocks change.
struct RecentWindowTests {
    private static func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone) ?? .gmt
        return calendar
    }

    private static func date(
        _ year: Int, _ month: Int, _ day: Int, hour: Int = 0, in calendar: Calendar
    ) throws -> Date {
        try #require(
            calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)))
    }

    /// New York's clocks go back on November 1, 2026, inside the window.
    @Test(arguments: ["GMT", "America/New_York"])
    func theRecentDaysAreNinetyWholeDaysEndingWithTodays(zone: String) throws {
        // Arrange: 18:00 on Wednesday, December 9, 2026
        let calendar = Self.calendar(zone)
        let now = try Self.date(2026, 12, 9, hour: 18, in: calendar)

        // Act
        let recent = try #require(PracticeMethod.recentWindow(endingAt: now, calendar: calendar))

        // Assert: from midnight on September 11, the 90th day back
        // counting today, up to now
        #expect(recent.start == (try Self.date(2026, 9, 11, in: calendar)))
        #expect(recent.end == now)
        let days = try #require(
            calendar.dateComponents([.day], from: recent.start, to: now).day)
        #expect(days + 1 == PracticeMethod.recentDays)
    }
}
