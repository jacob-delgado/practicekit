import Foundation
import Journal
import PracticeVocabulary
import Reports
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// What a review says above a session's steps: its day where the person
/// lives, its minutes, its song at full speed, how it ended and how it
/// felt.
@MainActor
struct ReportSessionHeadingTests {
    /// Monday, November 30, 12:00 UTC: 1 AM Tuesday in Auckland.
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)

    /// A report on one session of Song A, 7 of its 10 minutes practiced,
    /// ended as `ending` and rated `feeling`, the song's full speed
    /// `fullSpeed`, made where the person lives, in `zone`, the song
    /// renamed `retitled` after it was practiced.
    private static func report(
        endedAs ending: PracticeSession.Ending = .finished,
        felt feeling: PracticeSession.Feeling? = nil, fullSpeed: Int? = 92, in zone: String = "UTC",
        retitled: String? = nil
    ) throws -> PracticeReport {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        let journal = try Journal.inMemory(knowing: [songA: "Song A"])
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 10)],
            at: monday, calendar: calendar)
        try journal.end(
            session, as: ending, at: monday + 420,
            measured: .init(pausedSeconds: 0, tuningSeconds: 0, stepSeconds: []))
        if let feeling { try journal.rate(session, feeling: feeling, note: "") }
        try journal.keep(songA, titled: "Song A", atFullSpeed: fullSpeed)
        if let retitled { try journal.setTitle(retitled, ofSong: songA) }
        return try PracticeReport.make(
            from: journal, for: sam,
            in: DateInterval(start: calendar.startOfDay(for: monday), duration: 86_400),
            calendar: calendar)
    }

    /// "Monday, Nov 30", as the review names a session's day in `zone`.
    private static func said(_ day: Date, in zone: String = "UTC") throws -> String {
        let timeZone = try #require(TimeZone(identifier: zone))
        return day.formatted(Date.FormatStyle(timeZone: timeZone).weekday(.wide).month().day())
    }

    @Test func aSessionIsHeadedByItsDayItsMinutesItsSongAtFullSpeedAndHowItFelt() throws {
        // Arrange
        let report = try Self.report(felt: .aboutRight)
        let session = try #require(report.sessions.first)

        // Act
        let heading = report.heading(of: session)

        // Assert
        let day = try Self.said(Self.monday)
        #expect(
            heading == "\(day): 7 of 10 minutes, Song A (full speed 92 BPM), felt about right")
    }

    /// The session is Monday's in UTC and Tuesday's in Auckland.
    @Test(arguments: ["UTC", "Pacific/Auckland"])
    func aSessionIsHeadedByItsDayWhereThePersonLives(zone: String) throws {
        // Arrange
        let report = try Self.report(in: zone)
        let session = try #require(report.sessions.first)

        // Act
        let heading = report.heading(of: session)

        // Assert
        let day = try Self.said(Self.monday, in: zone)
        #expect(heading.hasPrefix("\(day): "), "\(heading)")
    }

    /// The day each reviews starts at 11:00 UTC: Monday in Pago Pago,
    /// Tuesday in Auckland, so a day named where the reader is would be
    /// wrong for one of them wherever the reader is.
    @Test(arguments: ["Pacific/Pago_Pago", "Pacific/Auckland"])
    func aReviewedDayIsNamedWhereThePersonLives(zone: String) throws {
        // Arrange
        let report = try Self.report(in: zone)
        let day = try #require(report.daysToReview().first)

        // Act
        let name = report.name(ofDay: day)

        // Assert
        #expect(name == (try Self.said(Self.monday, in: zone)))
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
        let day = try Self.said(Self.monday)
        #expect(heading == "\(day): 7 of 10 minutes, Song A\(said)")
    }

    /// A song is named by the title the journal keeps, the last a person
    /// gave it, the library's or not: one moved to the Trash is named as
    /// it was.
    @Test func aSessionIsHeadedByTheTitleTheJournalKeeps() throws {
        // Arrange
        let report = try Self.report(fullSpeed: nil, retitled: "Harbor Road")
        let session = try #require(report.sessions.first)

        // Act
        let heading = report.heading(of: session)

        // Assert
        let day = try Self.said(Self.monday)
        #expect(heading == "\(day): 7 of 10 minutes, Harbor Road")
    }
}
