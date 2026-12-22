import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song these tests practice.
private let song = SongID()

/// The journal's days, practice days, blocks and counted play group a
/// session and a play by the day it counts for: the day it began, in the
/// time zone it began in, never by the reader's day of its start.
@MainActor
struct SessionDaysTests {
    /// Gregorian, in the time zone named `identifier`.
    private static func calendar(_ identifier: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: identifier) ?? .gmt
        return calendar
    }

    private static let newYork = calendar("America/New_York")
    private static let tokyo = calendar("Asia/Tokyo")
    private static let losAngeles = calendar("America/Los_Angeles")

    /// `hour`:`minute` on December `day`, 2026, in `calendar`'s zone.
    private static func moment(
        _ day: Int, _ hour: Int, _ minute: Int = 0, in calendar: Calendar
    ) throws -> Date {
        try #require(
            calendar.date(
                from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute)))
    }

    /// A session of Sam's on the song, begun at `start` in `calendar`'s
    /// zone, finished `minutes` later.
    private static func practice(
        _ journal: Journal, _ person: Person, at start: Date, in calendar: Calendar,
        minutes: Double = 15
    ) throws -> PracticeSession {
        let session = try journal.startSession(
            for: person, song: song, steps: [(.song, 10)], at: start, calendar: calendar)
        try journal.finish(session, at: start + minutes * 60, pausedSeconds: 0)
        return session
    }

    /// The day `date` falls on in New York.
    private static func dayInNewYork(_ date: Date) -> DayNumber {
        DayNumber(date, in: newYork)
    }

    /// The week of Monday, December 7, 2026, as New York reads it.
    private static func weekInNewYork() throws -> DateInterval {
        DateInterval(
            start: try moment(7, 0, in: newYork), end: try moment(14, 0, in: newYork))
    }

    /// Where each day of the week starts in New York, Monday first.
    private static func dayStartsInNewYork() throws -> [Date] {
        try (7...13).map { try moment($0, 0, in: newYork) }
    }

    /// A traveler's week, one session a day by the day where it began:
    /// Monday to Thursday in Tokyo, Friday to Sunday in Los Angeles, and
    /// on Saturday five minutes' play from 23:50 counted as practice.
    /// Read in New York by its start, Monday's is on Sunday the 6th,
    /// Wednesday and Thursday's both on Wednesday, Friday's on Saturday,
    /// Saturday's on Sunday and Sunday's on Monday the 14th.
    private static func travelersWeek(
        _ journal: Journal, _ person: Person
    ) throws -> [PracticeSession] {
        let begun: [(at: Date, calendar: Calendar)] = [
            (try moment(7, 9, in: tokyo), tokyo), (try moment(8, 9, in: tokyo), tokyo),
            (try moment(9, 23, in: tokyo), tokyo), (try moment(10, 9, in: tokyo), tokyo),
            (try moment(11, 22, in: losAngeles), losAngeles),
            (try moment(12, 23, 30, in: losAngeles), losAngeles),
            (try moment(13, 22, in: losAngeles), losAngeles),
        ]
        let sessions = try begun.map { try practice(journal, person, at: $0.at, in: $0.calendar) }
        let play = try #require(
            try journal.recordPlay(
                of: song, for: person, from: try moment(12, 23, 50, in: losAngeles),
                seconds: 300, calendar: losAngeles))
        try journal.countAsPractice(play)
        return sessions
    }

    @Test func aTravelersWeekIsOneDayASessionWhereEachBegan() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try Self.travelersWeek(journal, sam)

        // Act
        let days = try journal.days(
            for: sam, in: try Self.weekInNewYork(), calendar: Self.newYork)

        // Assert: Sunday to Monday, newest first, none doubled or missed;
        // Saturday's play beside Saturday's session
        #expect(days.map(\.day) == (try Self.dayStartsInNewYork()).reversed())
        #expect(days.map(\.sessions.count) == Array(repeating: 1, count: 7))
        #expect(days.map(\.countedPlays.count) == [0, 1, 0, 0, 0, 0, 0])
    }

    @Test func aTravelersWeekIsSevenPracticeDays() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try Self.travelersWeek(journal, sam)

        // Act
        let days = try journal.practiceDays(
            for: sam, in: try Self.weekInNewYork(), calendar: Self.newYork)

        // Assert
        #expect(Set(days.keys) == Set(try Self.dayStartsInNewYork().map(Self.dayInNewYork)))
    }

    @Test func aTravelersPlayCountsOnTheDayItBegan() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try Self.travelersWeek(journal, sam)

        // Act
        let played = try journal.countedPlaySeconds(
            for: sam, in: try Self.weekInNewYork(), calendar: Self.newYork)

        // Assert: Saturday's
        #expect(played == [Self.dayInNewYork(try Self.moment(12, 0, in: Self.newYork)): 300])
    }

    @Test func aTravelersFirstDayAndBlockBeginOnTheDayTheyBegan() async throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try Self.travelersWeek(journal, sam)
        let sunday = try Self.moment(13, 12, in: Self.newYork)

        // Act
        let first = try journal.firstPracticeDay(of: sam, before: sunday, calendar: Self.newYork)
        let position = try journal.blockPosition(
            for: sam, at: sunday, blockWeeks: 12, calendar: Self.newYork)
        let weeks = try await journal.blockWeeks(
            for: sam, at: sunday, blockWeeks: 12, goalDays: 5, inARow: 5,
            calendar: Self.newYork)

        // Assert: Monday the 7th, the week its first, all seven days in it
        #expect(first == Self.dayInNewYork(try Self.moment(7, 0, in: Self.newYork)))
        #expect(position == BlockPosition(block: 1, week: 1))
        #expect(weeks.first?.start == (try Self.moment(7, 0, in: Self.newYork)))
        #expect(weeks.first?.fullDays == 7)
        #expect(weeks.first?.metGoal == true)
    }

    /// The month's tallies find a session its days hold, though it began
    /// before the month by the reader's clock.
    @Test func theTalliesOfADayFindItsSessionWhereverItsStartFalls() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let monday = try #require(try Self.travelersWeek(journal, sam).first)
        let week = try Self.weekInNewYork()
        let days = try journal.days(for: sam, in: week, calendar: Self.newYork)

        // Act
        let tallies = try journal.tallies(
            ofSessions: days.flatMap(\.sessions).map(\.id), of: sam, in: week,
            calendar: Self.newYork)

        // Assert
        #expect(tallies.count == 7)
        #expect(tallies[monday.id] != nil)
    }

    /// A session from 23:40 to 00:20 is on the day it began, in each of
    /// the journal's groupings, and on no other.
    @Test func aSessionAcrossMidnightIsOnTheDayItBegan() async throws {
        // Arrange: Monday 23:40 to Tuesday 00:20 in New York
        let journal = try Journal.inMemory(knowing: song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        _ = try Self.practice(
            journal, sam, at: try Self.moment(7, 23, 40, in: Self.newYork), in: Self.newYork,
            minutes: 40)
        let monday = try Self.moment(7, 0, in: Self.newYork)
        let tuesday = DateInterval(start: monday + 86_400, duration: 86_400)

        // Act
        let week = try journal.days(
            for: sam, in: try Self.weekInNewYork(), calendar: Self.newYork)
        let onTuesday = try journal.days(for: sam, in: tuesday, calendar: Self.newYork)
        let practiced = try journal.practiceDays(
            for: sam, in: try Self.weekInNewYork(), calendar: Self.newYork)
        let block = try await journal.blockWeeks(
            for: sam, at: tuesday.start, blockWeeks: 12, goalDays: 5, inARow: 5,
            calendar: Self.newYork)

        // Assert
        #expect(week.map(\.day) == [monday])
        #expect(onTuesday.isEmpty)
        #expect(Set(practiced.keys) == [Self.dayInNewYork(monday)])
        #expect(block.first.map { $0.fullDays + $0.shortDays } == 1)
    }
}
