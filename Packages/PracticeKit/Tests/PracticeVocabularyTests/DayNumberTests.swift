import Foundation
import PracticeVocabulary
import Testing

/// A calendar day as the journal keeps it: the count of days from
/// 2001-01-01 of the day as lived in the person's time zone, whatever
/// calendar their Mac is set to. The next day is always one more: across
/// a month's end, a leap day, a day daylight saving shortens or
/// lengthens, an era's change, a leap month, or a calendar whose years
/// count from another start.
struct DayNumberTests {
    /// A day under a calendar, at noon in Tokyo, with its count of days
    /// from 2001-01-01.
    struct Day: Sendable, CustomTestStringConvertible {
        let calendar: Calendar.Identifier
        let year: Int
        let month: Int
        let day: Int
        let count: Int

        var testDescription: String { "\(calendar) \(year)-\(month)-\(day)" }

        /// Noon of the day, in Tokyo.
        var noon: Date { DayNumberTests.noon(year, month, day, in: DayNumberTests.tokyo) }
    }

    /// Days in a row from a first day's noon in a time zone.
    struct Run: Sendable, CustomTestStringConvertible {
        let name: String
        let timeZone: TimeZone
        let year: Int
        let month: Int
        let day: Int
        let days: Int

        var testDescription: String { name }

        /// The noon of each day of the run, in its time zone.
        var noons: [Date] {
            let calendar = DayNumberTests.calendar(.gregorian, in: timeZone)
            let first = DayNumberTests.noon(year, month, day, in: timeZone)
            return (0..<days).compactMap { calendar.date(byAdding: .day, value: $0, to: first) }
        }
    }

    static let tokyo = TimeZone(identifier: "Asia/Tokyo") ?? .gmt
    static let newYork = TimeZone(identifier: "America/New_York") ?? .gmt

    /// `identifier`'s calendar in `zone`.
    static func calendar(_ identifier: Calendar.Identifier, in zone: TimeZone = tokyo) -> Calendar {
        var calendar = Calendar(identifier: identifier)
        calendar.timeZone = zone
        return calendar
    }

    /// Noon of the Gregorian day `year`-`month`-`day` in `timeZone`.
    static func noon(_ year: Int, _ month: Int, _ day: Int, in timeZone: TimeZone) -> Date {
        calendar(.gregorian, in: timeZone).date(
            from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .distantPast
    }

    /// Across Heisei's end and Reiwa's start, before, in and after 2023's
    /// leap month, and in a Buddhist year 543 ahead.
    static let days = [
        Day(calendar: .japanese, year: 2019, month: 4, day: 30, count: 6_693),
        Day(calendar: .japanese, year: 2019, month: 5, day: 1, count: 6_694),
        Day(calendar: .chinese, year: 2023, month: 3, day: 21, count: 8_114),
        Day(calendar: .chinese, year: 2023, month: 3, day: 23, count: 8_116),
        Day(calendar: .chinese, year: 2023, month: 4, day: 20, count: 8_144),
        Day(calendar: .buddhist, year: 2026, month: 12, day: 16, count: 9_480),
        Day(calendar: .gregorian, year: 2024, month: 2, day: 29, count: 8_459),
    ]

    @Test(arguments: days)
    func aDayCountsTheDaysFrom2001(day: Day) {
        // Act
        let number = DayNumber(day.noon, in: Self.calendar(day.calendar))

        // Assert
        #expect(number.rawValue == day.count)
    }

    @Test(arguments: days)
    func aDayStartsAtItsMidnight(day: Day) {
        // Arrange
        let calendar = Self.calendar(day.calendar)

        // Act
        let start = DayNumber(day.noon, in: calendar).start(in: calendar)

        // Assert
        #expect(start == calendar.startOfDay(for: day.noon))
    }

    @Test(arguments: [Calendar.Identifier.japanese, .chinese, .buddhist])
    func daysKeepTheirOrderAcrossTheCalendarsTurns(calendar identifier: Calendar.Identifier) {
        // Arrange
        let calendar = Self.calendar(identifier)
        let noons = Self.days.map(\.noon).sorted()

        // Act
        let numbers = noons.map { DayNumber($0, in: calendar) }

        // Assert
        #expect(numbers == numbers.sorted())
        #expect(Set(numbers).count == noons.count)
    }

    /// Each day is one more than the day before, and starts at its own
    /// midnight: across a month's end, February's end in a leap year, and
    /// the days New York's clocks spring forward (23 hours) and fall back
    /// (25 hours).
    @Test(arguments: [
        Run(name: "January's end", timeZone: tokyo, year: 2026, month: 1, day: 31, days: 2),
        Run(name: "a leap February's end", timeZone: tokyo, year: 2024, month: 2, day: 28, days: 3),
        Run(name: "spring forward", timeZone: newYork, year: 2026, month: 3, day: 7, days: 3),
        Run(name: "fall back", timeZone: newYork, year: 2026, month: 10, day: 31, days: 3),
    ])
    func eachDayIsOneMoreThanTheDayBefore(run: Run) throws {
        // Arrange
        let calendar = Self.calendar(.gregorian, in: run.timeZone)
        let noons = run.noons

        // Act
        let counts = noons.map { DayNumber($0, in: calendar).rawValue }

        // Assert
        let first = try #require(counts.first)
        #expect(counts == Array(first..<first + run.days))
        #expect(
            counts.map { DayNumber(rawValue: $0)?.start(in: calendar) }
                == noons.map(calendar.startOfDay(for:)))
    }

    /// The day is the calendar's time zone's: one moment is the 16th in
    /// Los Angeles and the 17th in Tokyo, the day after.
    @Test func aDayIsTheCalendarsTimeZones() throws {
        // Arrange
        let moment = Date(timeIntervalSince1970: 1_797_484_800)  // 2026-12-17 05:20 UTC
        let losAngeles = Self.calendar(
            .gregorian, in: try #require(TimeZone(identifier: "America/Los_Angeles")))

        // Act
        let there = DayNumber(moment, in: losAngeles)
        let here = DayNumber(moment, in: Self.calendar(.gregorian))

        // Assert
        #expect(there.rawValue == 9_480)
        #expect(here.rawValue == 9_481)
    }

    /// The days kept run from 1900-01-01, day -36,890, through
    /// 2199-12-31, day 72,682: a day's digits, as an earlier journal kept
    /// them, are no day.
    @Test(arguments: [
        (-36_890, true), (-36_891, false), (0, true), (9_481, true), (72_682, true),
        (72_683, false), (20_240_229, false),
    ])
    func onlyACountOfTheDaysKeptIsADay(rawValue: Int, isDay: Bool) {
        // Act
        let number = DayNumber(rawValue: rawValue)

        // Assert
        #expect((number != nil) == isDay)
    }

    /// A read from the distant past begins at the first day kept, and one
    /// to the distant future ends at the last.
    @Test func aMomentOutsideTheDaysKeptIsTheNearestDayKept() {
        // Arrange
        let calendar = Self.calendar(.gregorian)

        // Act
        let past = DayNumber(.distantPast, in: calendar)
        let future = DayNumber(.distantFuture, in: calendar)

        // Assert
        #expect(past == DayNumber(rawValue: -36_890))
        #expect(future == DayNumber(rawValue: 72_682))
    }
}
