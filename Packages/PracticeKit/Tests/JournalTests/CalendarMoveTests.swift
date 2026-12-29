import Foundation
import Journal
import Testing

struct CalendarMoveTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles") ?? .gmt
        return calendar
    }

    /// Noon on `year`-`month`-`day` in the test's calendar.
    private static func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)) ?? .now
    }

    @Test(arguments: [
        (CalendarMove.previousDay, date(2026, 12, 15)),
        (.nextDay, date(2026, 12, 17)),
        (.previousWeek, date(2026, 12, 9)),
        (.nextWeek, date(2026, 12, 23)),
        (.previousMonth, date(2026, 11, 16)),
        (.nextMonth, date(2027, 1, 16)),
    ])
    func eachMoveLandsOnTheStartOfItsDay(move: CalendarMove, landsOn expected: Date) {
        // Arrange
        let afternoon = Self.date(2026, 12, 16, hour: 15)

        // Act
        let landed = move.day(from: afternoon, in: Self.calendar)

        // Assert
        #expect(landed == expected)
    }

    @Test(arguments: [
        (CalendarMove.nextDay, date(2026, 12, 31), date(2027, 1, 1)),
        (.previousDay, date(2027, 1, 1), date(2026, 12, 31)),
        (.nextWeek, date(2026, 12, 28), date(2027, 1, 4)),
        (.previousWeek, date(2027, 1, 3), date(2026, 12, 27)),
    ])
    func movesCrossAMonthAndAYear(move: CalendarMove, from day: Date, landsOn expected: Date) {
        // Act
        let landed = move.day(from: day, in: Self.calendar)

        // Assert
        #expect(landed == expected)
    }

    @Test(arguments: [
        (CalendarMove.nextMonth, date(2027, 1, 31), date(2027, 2, 28)),
        (.previousMonth, date(2026, 12, 31), date(2026, 11, 30)),
        (.nextMonth, date(2028, 1, 30), date(2028, 2, 29)),
    ])
    func aMonthMoveKeepsTheDayOrTheMonthsLast(
        move: CalendarMove, from day: Date, landsOn expected: Date
    ) {
        // Act
        let landed = move.day(from: day, in: Self.calendar)

        // Assert
        #expect(landed == expected)
    }

    @Test func aDayMoveAcrossTheClocksChangeLandsOnTheNextDaysStart() {
        // Arrange: the clocks go back an hour that night in Los Angeles,
        // so the day is 25 hours long.
        let dayTheClocksChange = Self.date(2026, 11, 1)

        // Act
        let landed = CalendarMove.nextDay.day(from: dayTheClocksChange, in: Self.calendar)

        // Assert
        #expect(landed == Self.date(2026, 11, 2))
    }
}
