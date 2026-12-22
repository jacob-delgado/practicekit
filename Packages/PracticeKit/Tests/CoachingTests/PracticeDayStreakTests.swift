import Foundation
import Journal
import Practice
import PracticeVocabulary
import Testing

/// The streak counts the days the journal says were practiced, as
/// Progress reads them: a session on the day it began where it began,
/// whichever time zone reads it after.
@MainActor
struct PracticeDayStreakTests {
    /// Gregorian, in the time zone named `identifier`.
    private static func calendar(_ identifier: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: identifier) ?? .gmt
        return calendar
    }

    /// `hour`:`minute` on December `day`, 2026, in `calendar`'s zone.
    private static func moment(
        _ day: Int, _ hour: Int, _ minute: Int = 0, in calendar: Calendar
    ) throws -> Date {
        try #require(
            calendar.date(
                from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute)))
    }

    /// Monday to Thursday in Tokyo, Friday to Sunday in Los Angeles, a
    /// session a day where it began: read in New York by their starts,
    /// Tuesday, Thursday and Friday hold none.
    @Test func aTravelersWeekIsAStreakOfSeven() throws {
        // Arrange
        let song = SongID()
        let journal = try Journal(storage: .inMemory)
        try journal.begin(
            FoundSong(
                id: song, title: "Harbor Road", recordingSeconds: 180, stemsID: UUID(),
                foundTempoBPM: 100))
        try journal.finish(song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let (tokyo, losAngeles) = (
            Self.calendar("Asia/Tokyo"), Self.calendar("America/Los_Angeles")
        )
        let newYork = Self.calendar("America/New_York")
        for (day, hour, minute, calendar) in [
            (7, 9, 0, tokyo), (8, 9, 0, tokyo), (9, 23, 0, tokyo), (10, 9, 0, tokyo),
            (11, 22, 0, losAngeles), (12, 23, 30, losAngeles), (13, 22, 0, losAngeles),
        ] {
            let start = try Self.moment(day, hour, minute, in: calendar)
            let session = try journal.startSession(
                for: sam, song: song, steps: [(.song, 10)], at: start, calendar: calendar)
            try journal.finish(session, at: start + 900, pausedSeconds: 0)
        }
        let now = try Self.moment(14, 9, in: newYork)

        // Act
        let practiced = try journal.practiceDays(
            for: sam, in: DateInterval(start: .distantPast, end: now), calendar: newYork)
        let streak = Streak.days(practiced: Set(practiced.keys), today: DayNumber(now, in: newYork))

        // Assert: Monday to Sunday, and Monday the 14th not yet missed
        #expect(streak.current == 7)
        #expect(streak.longest == 7)
    }
}
