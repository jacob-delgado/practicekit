import Foundation
import Journal
import PracticeVocabulary
import Reports
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// The days a review goes through, which session each take that came with
/// a report is heard under, and the day a comment on a take is filed
/// under: the person's, where they live, whoever reads the report.
@MainActor
struct ReportTakesTests {
    /// Monday, November 30, 10:00 UTC: 11 PM in Auckland.
    private static let monday = Date(timeIntervalSince1970: 1_796_032_800)

    /// A report on Song A sessions at 10:00 and 14:00 UTC on Monday, with
    /// takes of Song A at 9:50, 10:20 and 14:30, of Song B at 10:30, and
    /// of Song A on Tuesday at 10:00, made where the person lives, in
    /// `zone`.
    private static func report(in zone: String) throws -> PracticeReport {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for hour in [0.0, 4] {
            let start = monday + hour * 3_600
            let session = try journal.startSession(
                for: sam, plannedMinutes: 10, song: songA, steps: [(.song, 10)],
                at: start)
            try journal.finish(session, at: start + 600, pausedSeconds: 0)
        }
        var report = try PracticeReport.make(
            from: journal, for: sam, in: DateInterval(start: monday - 86_400, duration: 259_200),
            titles: [songA: "Song A"], calendar: calendar)
        report.recordings = [
            ("Song A", -10), ("Song A", 20), ("Song B", 30), ("Song A", 270), ("Song A", 1_440),
        ].map { song, minutes in
            PracticeReport.Recording(
                song: song, recordedAt: monday + Double(minutes) * 60, speed: 1)
        }
        return report
    }

    /// In UTC both sessions are Monday's and Tuesday has a take alone; in
    /// Auckland, 14:00 UTC is 3 AM Tuesday, so each day has a session.
    @Test(arguments: [
        ("UTC", [-36_000.0, 50_400], [[0.0, 14_400], []]),
        ("Pacific/Auckland", [-82_800, 3_600], [[0], [14_400]]),
    ])
    func aReviewGoesThroughThePersonsDaysWithASessionOrATake(
        zone: String, days: [TimeInterval], sessions: [[TimeInterval]]
    ) throws {
        // Arrange
        let report = try Self.report(in: zone)

        // Act
        let reviewed = report.daysToReview()

        // Assert: each day at its start where the person lives, with the
        // sessions that began on it
        #expect(reviewed == days.map { Self.monday + $0 })
        #expect(
            reviewed.map { report.sessions(on: $0).map(\.startedAt) }
                == sessions.map { $0.map { Self.monday + $0 } })
    }

    /// In UTC, Tuesday's take is a day after both sessions; in Auckland it
    /// is 11 PM on the day of the second.
    @Test(arguments: [
        ("UTC", [[1_200.0], [16_200]], [-600.0, 1_800, 86_400]),
        ("Pacific/Auckland", [[1_200], [16_200, 86_400]], [-600, 1_800]),
    ])
    func aTakeIsHeardUnderTheSessionOnItsSongBeforeItThatDay(
        zone: String, heard: [[TimeInterval]], loose: [TimeInterval]
    ) throws {
        // Arrange
        let report = try Self.report(in: zone)

        // Act
        let underEach = report.sessions.map { report.recordings(of: $0) }
        let onTheirOwn = report.recordingsOutsideSessions()

        // Assert: each heard under its session, and the rest on their own:
        // before the first session, another song, or no session that day
        #expect(
            underEach.map { $0.map(\.recordedAt) } == heard.map { $0.map { Self.monday + $0 } })
        #expect(onTheirOwn.map(\.recordedAt) == loose.map { Self.monday + $0 })
    }

    /// The 14:30 UTC take is Monday's in UTC and Tuesday's in Auckland.
    @Test(arguments: [("UTC", -36_000.0), ("Pacific/Auckland", 3_600)])
    func aCommentOnATakesMomentIsFiledUnderItsDayWhereThePersonLives(
        zone: String, day: TimeInterval
    ) throws {
        // Arrange
        let report = try Self.report(in: zone)
        let take = try #require(report.recordings.first { $0.recordedAt == Self.monday + 16_200 })

        // Act
        let filed = report.day(of: take)

        // Assert: its day's start, one the review goes through
        #expect(filed == Self.monday + day)
        #expect(report.daysToReview().contains(filed))
    }
}
