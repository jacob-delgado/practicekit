import Foundation
import Practice
import Testing

/// A Progress chart's day axis: the range chosen, in whole days ending
/// with today, so one day of data is one narrow bar labeled with its
/// date, never a day spread over clock hours.
struct DayAxisTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// 2026-12-11 00:00 UTC.
    private static let today = Date(timeIntervalSince1970: 1_796_947_200)

    private static func day(_ offset: Int) -> Date {
        today + Double(offset) * 86_400
    }

    @Test(arguments: [
        (days: 7, first: -6, step: Calendar.Component.day),
        (days: 30, first: -29, step: .weekOfYear),
        (days: 84, first: -83, step: .weekOfYear),
    ])
    func aRangeIsItsWholeDaysEndingWithToday(days: Int, first: Int, step: Calendar.Component) {
        // Arrange: one day of data, this afternoon
        let afternoon = Self.today + 15 * 3_600

        // Act
        let axis = DayAxis(
            lastDays: days, dataDays: [afternoon], today: afternoon, calendar: Self.calendar)

        // Assert: from the first day's start to the end of today
        #expect(axis.domain == Self.day(first)...Self.day(1))
        #expect(axis.step == step)
    }

    @Test func allRunsFromTheFirstDayCharted() {
        // Arrange: data from 20 days ago
        let dataDays = [Self.day(-20) + 9 * 3_600, Self.day(-3)]

        // Act
        let axis = DayAxis(
            lastDays: nil, dataDays: dataDays, today: Self.today + 3_600,
            calendar: Self.calendar)

        // Assert
        #expect(axis.domain == Self.day(-20)...Self.day(1))
        #expect(axis.step == .weekOfYear)
    }

    @Test func allWithOneDayStillShowsAWeek() {
        // Arrange: one day of data, today
        let dataDays = [Self.today + 9 * 3_600]

        // Act
        let axis = DayAxis(
            lastDays: nil, dataDays: dataDays, today: Self.today + 10 * 3_600,
            calendar: Self.calendar)

        // Assert: a narrow bar on today, not one filling the chart
        #expect(axis.domain == Self.day(-6)...Self.day(1))
        #expect(axis.step == .day)
    }

    @Test func allOverMonthsStepsByMonth() {
        // Arrange: data from 200 days ago
        let dataDays = [Self.day(-200)]

        // Act
        let axis = DayAxis(
            lastDays: nil, dataDays: dataDays, today: Self.today, calendar: Self.calendar)

        // Assert
        #expect(axis.domain == Self.day(-200)...Self.day(1))
        #expect(axis.step == .month)
    }
}
