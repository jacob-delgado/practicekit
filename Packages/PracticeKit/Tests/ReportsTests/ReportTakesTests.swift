import Foundation
import Journal
import PracticeVocabulary
import Reports
import Testing
import Theory

/// The song "Song A" names in these tests.
private let songA = SongID()

/// The days a review goes through, which session each take that came with
/// a report is heard under, and the day a comment on a take is filed
/// under: the person's, where they live, whoever reads the report.
@MainActor
struct ReportTakesTests {
    /// Monday, November 30, 10:00 UTC: 11 PM in Auckland.
    private static let monday = Date(timeIntervalSince1970: 1_796_032_800)

    /// A report on Song A sessions of ten minutes at 10:00 and 14:00 UTC on
    /// Monday, with takes of Song A at 9:50, 10:05, 10:20 and 14:05, of
    /// Song B at 10:07, and of Song A on Tuesday at 10:00, made where the
    /// person lives, in `zone`.
    private static func report(in zone: String) throws -> PracticeReport {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        let journal = try Journal.inMemory(knowing: [songA: "Song A"])
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for hour in [0.0, 4] {
            let start = monday + hour * 3_600
            let session = try journal.startSession(
                for: sam, song: songA, steps: [(.song, 10)],
                at: start, calendar: calendar)
            try journal.finish(session, at: start + 600, pausedSeconds: 0)
        }
        var report = try PracticeReport.make(
            from: journal, for: sam, in: DateInterval(start: monday - 86_400, duration: 259_200),
            calendar: calendar)
        let songAInReport = PracticeReport.Song(id: songA, name: "Song A")
        let songBInReport = PracticeReport.Song(id: SongID(), name: "Song B")
        report.recordings = [
            (songAInReport, -10), (songAInReport, 5), (songBInReport, 7), (songAInReport, 20),
            (songAInReport, 245), (songAInReport, 1_440),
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

    /// Wherever the person lives, a take is heard under the session it
    /// was recorded in, from its start to its end; in Auckland, Tuesday's
    /// take is 11 PM on the day of the second session, and stands on its
    /// own all the same.
    @Test(arguments: ["UTC", "Pacific/Auckland"])
    func aTakeIsHeardUnderTheSessionOnItsSongItWasRecordedIn(zone: String) throws {
        // Arrange
        let report = try Self.report(in: zone)

        // Act
        let underEach = report.sessions.map { report.recordings(of: $0) }
        let onTheirOwn = report.recordingsOutsideSessions()

        // Assert: each heard under its session, and the rest on their own:
        // before the first session, on another song, after the first
        // ended, or on the day after
        #expect(
            underEach.map { $0.map(\.recordedAt) }
                == [[300], [14_700]].map { $0.map { Self.monday + $0 } })
        #expect(
            onTheirOwn.map(\.recordedAt) == [-600, 420, 1_200, 86_400].map { Self.monday + $0 })
    }

    /// The 14:05 UTC take, heard under the 14:00 session, is Monday's in
    /// UTC and Tuesday's in Auckland.
    @Test(arguments: [("UTC", -36_000.0), ("Pacific/Auckland", 3_600)])
    func aCommentOnATakesMomentIsFiledUnderItsDayWhereThePersonLives(
        zone: String, day: TimeInterval
    ) throws {
        // Arrange
        let report = try Self.report(in: zone)
        let take = try #require(report.recordings.first { $0.recordedAt == Self.monday + 14_700 })

        // Act
        let filed = report.day(of: take)

        // Assert: its day's start, one the review goes through
        #expect(filed == Self.monday + day)
        #expect(report.daysToReview().contains(filed))
    }
}

/// How a shared take says the song played as it was recorded.
struct ReportRecordingTests {
    private static let song = PracticeReport.Song(id: SongID(), name: "Song A")

    @Test(arguments: [
        (1.0, KeyShift.none, ""),
        (0.75, KeyShift.none, " at 75%"),
        (1.0, KeyShift.up(2), ", with Key a whole step up"),
        (0.75, KeyShift.down(1), " at 75%, with Key a half step down"),
    ])
    func aTakeSaysTheSpeedAndKeyItWasRecordedAt(speed: Double, key: KeyShift, said: String) {
        // Arrange
        let recording = PracticeReport.Recording(
            song: Self.song, recordedAt: .now, speed: speed, keyShift: key)

        // Act & Assert
        #expect(recording.asPlayed == said)
    }

    @Test func aTakesKeyComesBackFromItsFile() throws {
        // Arrange
        let recording = PracticeReport.Recording(
            song: Self.song, recordedAt: Date(timeIntervalSince1970: 1_796_040_000), speed: 1,
            keyShift: .down(3))

        // Act
        let read = try JSONDecoder().decode(
            PracticeReport.Recording.self, from: JSONEncoder().encode(recording))

        // Assert
        #expect(read == recording)
        #expect(read.keyShift == .down(3))
    }
}
