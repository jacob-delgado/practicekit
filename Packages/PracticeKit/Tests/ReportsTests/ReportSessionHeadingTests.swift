import Foundation
import Journal
import Reports
import Testing

/// What a review says above a session's steps: its day where the person
/// lives, its minutes, its song at full speed, how it ended and how it
/// felt.
@MainActor
struct ReportSessionHeadingTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// A report on one session of Song A, 7 of its 10 minutes practiced,
    /// ended as `ending` and rated `feeling`, the song's full speed
    /// `fullSpeed`.
    private static func report(
        endedAs ending: PracticeSession.Ending = .finished,
        felt feeling: PracticeSession.Feeling? = nil, fullSpeed: Int? = 92
    ) throws -> PracticeReport {
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, plannedMinutes: 10, songPath: "Songs/Song A", steps: [("song", 10)],
            at: monday)
        try journal.end(session, as: ending, at: monday + 420, pausedSeconds: 0, stepSeconds: [])
        if let feeling { try journal.rate(session, feeling: feeling, note: "") }
        return try PracticeReport.make(
            from: journal, for: sam, in: DateInterval(start: monday, duration: 86_400),
            fullSpeeds: fullSpeed.map { ["Songs/Song A": $0] } ?? [:], calendar: calendar)
    }

    /// "Monday, Nov 30", as the review names a session's day.
    private static func said(_ day: Date) -> String {
        day.formatted(Date.FormatStyle(timeZone: calendar.timeZone).weekday(.wide).month().day())
    }

    @Test func aSessionIsHeadedByItsDayItsMinutesItsSongAtFullSpeedAndHowItFelt() throws {
        // Arrange
        let report = try Self.report(felt: .aboutRight)
        let session = try #require(report.sessions.first)

        // Act
        let heading = report.heading(of: session)

        // Assert
        #expect(
            heading
                == "\(Self.said(Self.monday)): 7 of 10 min, Song A (full speed 92 BPM), felt about right"
        )
    }

    @Test(arguments: [
        (PracticeSession.Ending.finished, ""), (.stopped, ", stopped early"),
        (.interrupted, ", cut short"),
    ])
    func aSessionsHeadingSaysHowItEnded(_ ending: PracticeSession.Ending, said: String) throws {
        // Arrange: its song's full speed not known, and not rated
        let report = try Self.report(endedAs: ending, fullSpeed: nil)
        let session = try #require(report.sessions.first)

        // Act
        let heading = report.heading(of: session)

        // Assert
        #expect(heading == "\(Self.said(Self.monday)): 7 of 10 min, Song A\(said)")
    }
}
