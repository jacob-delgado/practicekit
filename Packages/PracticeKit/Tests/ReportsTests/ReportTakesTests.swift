import Foundation
import Journal
import Reports
import Testing

/// Which session each take that came with a report is heard under.
@MainActor
struct ReportTakesTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// Monday 10:00 UTC.
    private static let monday = Date(timeIntervalSince1970: 1_796_032_800)

    /// A report on Song A sessions at 10:00 and 14:00 on Monday, with
    /// takes of Song A at 9:50, 10:20 and 14:30, of Song B at 10:30, and
    /// of Song A on Tuesday.
    private static func report() throws -> PracticeReport {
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
}
