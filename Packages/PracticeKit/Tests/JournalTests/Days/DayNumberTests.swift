import Foundation
import Journal
import Testing

/// A calendar day as the journal keeps it: its Gregorian digits in the
/// person's time zone, whatever calendar their Mac is set to, so days
/// keep their order across an era's change, a leap month or a calendar
/// whose years count from another start.
struct DayNumberTests {
    /// A day under a calendar, at noon in its time zone, with the
    /// Gregorian digits it keeps.
    struct Day: Sendable, CustomTestStringConvertible {
        let calendar: Calendar.Identifier
        let year: Int
        let month: Int
        let day: Int

        var testDescription: String { "\(calendar) \(year)-\(month)-\(day)" }

        /// Noon of the day, in Tokyo.
        var noon: Date {
            var gregorian = Calendar(identifier: .gregorian)
            gregorian.timeZone = DayNumberTests.tokyo
            return gregorian.date(
                from: DateComponents(year: year, month: month, day: day, hour: 12))
                ?? .distantPast
        }

        var digits: Int { year * 10_000 + month * 100 + day }
    }

    static let tokyo = TimeZone(identifier: "Asia/Tokyo") ?? .gmt

    static func calendar(_ identifier: Calendar.Identifier) -> Calendar {
        var calendar = Calendar(identifier: identifier)
        calendar.timeZone = tokyo
        return calendar
    }

    /// Across Heisei's end and Reiwa's start, before, in and after 2023's
    /// leap month, and in a Buddhist year 543 ahead.
    static let days = [
        Day(calendar: .japanese, year: 2019, month: 4, day: 30),
        Day(calendar: .japanese, year: 2019, month: 5, day: 1),
        Day(calendar: .chinese, year: 2023, month: 3, day: 21),
        Day(calendar: .chinese, year: 2023, month: 3, day: 23),
        Day(calendar: .chinese, year: 2023, month: 4, day: 20),
        Day(calendar: .buddhist, year: 2026, month: 12, day: 16),
        Day(calendar: .gregorian, year: 2024, month: 2, day: 29),
    ]

    @Test(arguments: days)
    func aDayKeepsItsGregorianDigits(day: Day) {
        // Act
        let number = DayNumber(day.noon, in: Self.calendar(day.calendar))

        // Assert
        #expect(number.rawValue == day.digits)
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

    /// The day is the calendar's time zone's: one moment is the 16th in
    /// Los Angeles and the 17th in Tokyo.
    @Test func aDayIsTheCalendarsTimeZones() throws {
        // Arrange
        let moment = Date(timeIntervalSince1970: 1_797_484_800)  // 2026-12-17 05:20 UTC
        var losAngeles = Calendar(identifier: .gregorian)
        losAngeles.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))

        // Act
        let there = DayNumber(moment, in: losAngeles)
        let here = DayNumber(moment, in: Self.calendar(.gregorian))

        // Assert
        #expect(there.rawValue == 20_261_216)
        #expect(here.rawValue == 20_261_217)
    }

    @Test(arguments: [
        (20_240_229, true), (20_230_229, false), (20_261_301, false), (20_261_200, false),
        (0, false), (-20_261_216, false),
    ])
    func onlyADaysDigitsAreADay(rawValue: Int, isDay: Bool) {
        // Act
        let number = DayNumber(rawValue: rawValue)

        // Assert
        #expect((number != nil) == isDay)
    }
}
