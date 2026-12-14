import Foundation
import Journal
import Reports
import Testing

/// The days a review goes through, and which session each take that came
/// with a report is heard under.
@MainActor
struct ReportTakesTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// Monday 10:00 UTC.
    private static let monday = Date(timeIntervalSince1970: 1_796_032_800)

    /// A report on Song A sessions at 10:00 and 14:00 UTC on Monday, with
    /// takes of Song A at 9:50, 10:20 and 14:30, of Song B at 10:30, and
    /// of Song A on Tuesday, its days named by `calendar`.
    private static func report(calendar: Calendar = calendar) throws -> PracticeReport {
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for hour in [0.0, 4] {
            let start = monday + hour * 3_600
            let session = try journal.startSession(
                for: sam, plannedMinutes: 10, songPath: "Songs/Song A", steps: [("song", 10)],
                at: start)
            try journal.finish(session, at: start + 600, pausedSeconds: 0)
        }
        var report = try PracticeReport.make(
            from: journal, for: sam, in: DateInterval(start: monday - 36_000, duration: 172_800),
            calendar: calendar)
        report.recordings = [
            ("Song A", -10), ("Song A", 20), ("Song B", 30), ("Song A", 270), ("Song A", 1_440),
        ].map { song, minutes in
            PracticeReport.Recording(
                song: song, recordedAt: monday + Double(minutes) * 60, speed: 1)
        }
        return report
    }

    @Test func aTakeIsHeardUnderTheSessionOnItsSongBeforeIt() throws {
        // Arrange
        let report = try Self.report()
        let sessions = report.sessions

        // Act
        let heard = sessions.map { report.recordings(of: $0, calendar: Self.calendar) }

        // Assert: 10:20 under the first, 14:30 under the second
        #expect(
            heard.map { $0.map(\.recordedAt) } == [[Self.monday + 1_200], [Self.monday + 16_200]])
    }

    @Test func aTakeNoSessionClaimsIsHeardOnItsOwn() throws {
        // Arrange
        let report = try Self.report()

        // Act
        let loose = report.recordingsOutsideSessions(calendar: Self.calendar)

        // Assert: before the first session, another song, and another day
        #expect(loose.map(\.recordedAt) == [-600, 1_800, 86_400].map { Self.monday + $0 })
    }

    @Test func aReviewGoesThroughEachDayWithASessionOrATake() throws {
        // Arrange
        let report = try Self.report()

        // Act
        let days = report.daysToReview

        // Assert: Monday with its two sessions, then Tuesday's take alone
        let monday = Self.calendar.startOfDay(for: Self.monday)
        #expect(days == [monday, monday + 86_400])
        #expect(
            days.map { report.sessions(on: $0).map(\.startedAt) } == [
                [Self.monday, Self.monday + 14_400], [],
            ])
    }

    @Test func aReviewsDaysAreThePersonsWhereTheyLive() throws {
        // Arrange: in Auckland, 10:00 UTC on Monday is 11 PM, and 14:00 is
        // 3 AM on Tuesday
        var auckland = Calendar(identifier: .gregorian)
        auckland.timeZone = try #require(TimeZone(identifier: "Pacific/Auckland"))
        let report = try Self.report(calendar: auckland)

        // Act
        let days = report.daysToReview

        // Assert: a session on each day
        #expect(
            days.map { report.sessions(on: $0).map(\.startedAt) } == [
                [Self.monday], [Self.monday + 14_400],
            ])
    }
}
