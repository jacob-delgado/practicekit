import Foundation
import Reports
import Testing

/// The days Share Practice Report covers for each choice: as many dates
/// as the choice names, today among them.
struct ReportDaysTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        calendar.firstWeekday = 1
        return calendar
    }

    /// Friday, December 11, 2026, 3 PM.
    private static let now = Date(timeIntervalSince1970: 1_797_001_200)

    /// The dates `interval` touches, from its first to the day of its end.
    private static func dates(in interval: DateInterval) -> Int {
        let first = calendar.startOfDay(for: interval.start)
        let last = calendar.startOfDay(for: max(interval.start, interval.end - 1))
        return (calendar.dateComponents([.day], from: first, to: last).day ?? 0) + 1
    }

    @Test func thirtyDaysAreThirtyDatesEndingNow() {
        // Act
        let interval = ReportDays.last30Days.interval(at: Self.now, calendar: Self.calendar)

        // Assert: Nov 12 to Dec 11, not Nov 11
        #expect(
            interval.start
                == Self.calendar.date(
                    byAdding: .day, value: -29, to: Self.calendar.startOfDay(for: Self.now)))
        #expect(interval.end == Self.now)
        #expect(Self.dates(in: interval) == 30)
    }

    @Test func thisWeekStartsOnItsFirstDay() {
        // Act
        let interval = ReportDays.thisWeek.interval(at: Self.now, calendar: Self.calendar)

        // Assert: Sunday to Friday
        #expect(Self.calendar.component(.weekday, from: interval.start) == 1)
        #expect(Self.dates(in: interval) == 6)
    }

    @Test func sinceTheLastLessonStartsOnItsDay() {
        // Arrange: a lesson on Tuesday
        let tuesday =
            Self.calendar.date(
                byAdding: .day, value: -3, to: Self.calendar.startOfDay(for: Self.now)) ?? Self.now

        // Act
        let interval = ReportDays.sinceLesson(tuesday).interval(
            at: Self.now, calendar: Self.calendar)

        // Assert
        #expect(interval.start == tuesday)
        #expect(Self.dates(in: interval) == 4)
    }

    @Test func sinceTheLastLessonWithNoneIsAWeekOfSevenDates() {
        // Act
        let interval = ReportDays.sinceLesson(nil).interval(at: Self.now, calendar: Self.calendar)

        // Assert
        #expect(Self.dates(in: interval) == 7)
        #expect(interval.start == Self.calendar.startOfDay(for: interval.start))
    }

    @Test func chosenDaysAreWholeDaysUpToNow() {
        // Arrange: Monday noon to Wednesday noon, and Thursday to next week
        let monday = Self.calendar.date(byAdding: .day, value: -4, to: Self.now) ?? Self.now
        let wednesday = Self.calendar.date(byAdding: .day, value: -2, to: Self.now) ?? Self.now
        let thursday = Self.calendar.date(byAdding: .day, value: -1, to: Self.now) ?? Self.now

        // Act
        let past = ReportDays.chosen(first: monday, last: wednesday)
            .interval(at: Self.now, calendar: Self.calendar)
        let toToday = ReportDays.chosen(first: thursday, last: Self.now + 7 * 86_400)
            .interval(at: Self.now, calendar: Self.calendar)

        // Assert
        #expect(past.start == Self.calendar.startOfDay(for: monday))
        #expect(past.end == Self.calendar.startOfDay(for: thursday))
        #expect(Self.dates(in: past) == 3)
        #expect(toToday.end == Self.now)
        #expect(Self.dates(in: toToday) == 2)
    }

    /// A first day typed after the last isn't snapped to it: the days
    /// are those from the earlier to the later.
    @Test func chosenDaysRunFromTheEarlierToTheLater() {
        // Arrange: Wednesday chosen first, Monday last
        let monday = Self.calendar.date(byAdding: .day, value: -4, to: Self.now) ?? Self.now
        let wednesday = Self.calendar.date(byAdding: .day, value: -2, to: Self.now) ?? Self.now
        let thursday = Self.calendar.date(byAdding: .day, value: -1, to: Self.now) ?? Self.now

        // Act
        let days = ReportDays.chosen(first: wednesday, last: monday)
            .interval(at: Self.now, calendar: Self.calendar)

        // Assert
        #expect(days.start == Self.calendar.startOfDay(for: monday))
        #expect(days.end == Self.calendar.startOfDay(for: thursday))
        #expect(Self.dates(in: days) == 3)
    }
}
