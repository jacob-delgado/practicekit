import Foundation
import Journal
import PracticeVocabulary
import Reports
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// A report names each session's day as the journal keeps it: the day it
/// began where it began, whatever the time zone the person reports from,
/// and however long past midnight it ran.
@MainActor
struct ReportSessionDaysTests {
    /// Monday, November 30, at midnight in New York, where Sam lives.
    private static let monday = Date(timeIntervalSince1970: 1_796_014_800)
    private static let day: TimeInterval = 86_400

    private static func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone) ?? .gmt
        return calendar
    }

    private static let newYork = calendar("America/New_York")

    /// Sam's journal on Song A, its full speed 100 BPM, and a sitting on
    /// it that holds five clean at `bpm`, begun at `start` in `zone`, for
    /// 40 minutes, noted `note`.
    private struct Sitting {
        let start: Date, zone: String, bpm: Int, note: String
    }

    /// Monday at 8 PM in New York, five clean at 80, "first"; then at
    /// 11:40 PM in Los Angeles, 2:40 AM Tuesday in New York, past its
    /// midnight, five clean at 90, "late".
    private static let monday8PM = Sitting(
        start: monday + 20 * 3_600, zone: "America/New_York", bpm: 80, note: "first")
    private static let monday1140PMInLosAngeles = Sitting(
        start: Date(timeIntervalSince1970: 1_796_110_800), zone: "America/Los_Angeles", bpm: 90,
        note: "late")

    private static func journal(_ sittings: [Sitting]) throws -> (Journal, Person) {
        let journal = try Journal.inMemory(knowing: [songA: "Song A"])
        try journal.keep(songA, titled: "Song A", atFullSpeed: 100)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for sitting in sittings {
            let session = try journal.startSession(
                for: sam, song: songA, steps: [(.song, 40)], at: sitting.start,
                calendar: calendar(sitting.zone))
            let step = try #require(session.orderedSteps.first)
            for rep in 1...5 {
                try journal.recordRep(
                    clean: true, coldRun: false, tempo: .song(speed: Double(sitting.bpm) / 100),
                    in: step, at: sitting.start + Double(rep) * 60)
            }
            try journal.finish(session, at: sitting.start + 2_400, pausedSeconds: 0)
            try journal.rate(session, feeling: nil, note: sitting.note)
        }
        return (journal, sam)
    }

    /// The report on Monday's two sittings, made in New York over `days`
    /// days from Monday, with notes kept private on `privateDays`.
    private static func report(
        days: Int = 3, from first: Date = monday, privateDays: Set<Date> = []
    ) throws -> PracticeReport {
        let (journal, sam) = try journal([monday8PM, monday1140PMInLosAngeles])
        return try PracticeReport.make(
            from: journal, for: sam,
            in: DateInterval(start: first, duration: Double(days) * Self.day),
            privateDays: privateDays, cleanInARow: 5, calendar: newYork)
    }

    @Test func aSessionPastMidnightWhereItBeganIsReviewedOnItsDay() throws {
        // Arrange: a take ten minutes into the late sitting
        var report = try Self.report()
        let late = try #require(report.sessions.last)
        let take = PracticeReport.Recording(
            song: .init(id: songA, name: "Song A"), recordedAt: late.startedAt + 600, speed: 1)
        report.recordings = [take]

        // Act
        let days = report.daysToReview()

        // Assert: Monday alone, both sittings and the take on it
        #expect(days == [Self.monday])
        #expect(report.sessions(on: Self.monday).map(\.note) == ["first", "late"])
        #expect(report.heading(of: late).hasPrefix("Monday"))
        #expect(report.recordings(of: late) == [take])
        #expect(report.day(of: take) == Self.monday)
    }

    /// A sitting begun at 11:55 PM Monday in New York, where the report
    /// names days, runs past its midnight: a take ten minutes in is heard
    /// under it, and reviewed on Monday, the day it began.
    @Test func aTakeInASittingPastMidnightIsHeardUnderItOnItsDay() throws {
        // Arrange
        let (journal, sam) = try Self.journal([
            Sitting(
                start: Self.monday + 23 * 3_600 + 55 * 60, zone: "America/New_York", bpm: 80,
                note: "midnight")
        ])
        var report = try PracticeReport.make(
            from: journal, for: sam, in: DateInterval(start: Self.monday, duration: 3 * Self.day),
            cleanInARow: 5, calendar: Self.newYork)
        let sitting = try #require(report.sessions.first)
        let take = PracticeReport.Recording(
            song: .init(id: songA, name: "Song A"), recordedAt: sitting.startedAt + 600, speed: 1)
        report.recordings = [take]

        // Act
        let heard = report.recordings(of: sitting)

        // Assert: under it, on Monday, and none on its own
        #expect(heard == [take])
        #expect(report.recordingsOutsideSessions() == [])
        #expect(report.day(of: take) == Self.monday)
        #expect(report.daysToReview() == [Self.monday])
    }

    @Test func itsDayIsCountedOnceInTheSummary() throws {
        // Arrange
        let report = try Self.report()

        // Act
        let summary = report.summary()

        // Assert
        #expect(summary.first == "Practiced on 1 day: 80 of 80 minutes")
    }

    @Test func itsTempoHeldIsOnItsDay() throws {
        // Arrange
        let report = try Self.report()

        // Act
        let trends = report.tempoTrends()

        // Assert: Monday's fastest, the late sitting's
        #expect(trends.map { $0.days.map(\.day) } == [[Self.monday]])
        #expect(trends.map { $0.days.map(\.bpm) } == [[90]])
    }

    /// A report on Monday alone holds both sittings, and one on Tuesday
    /// alone neither.
    @Test(arguments: [(0, ["first", "late"]), (1, [])])
    func aReportOfADayHoldsTheSessionsOnIt(dayAfterMonday: Int, notes: [String]) throws {
        // Arrange
        let first = Self.monday + Double(dayAfterMonday) * Self.day

        // Act
        let report = try Self.report(days: 1, from: first)

        // Assert
        #expect(report.sessions.map(\.note) == notes)
    }

    @Test func itsNoteIsKeptPrivateWithItsDays() throws {
        // Act
        let report = try Self.report(privateDays: [Self.monday])

        // Assert
        #expect(report.sessions.map(\.note) == ["", ""])
    }

    @Test func theDaysOfferedToShareHaveItsNoteOnItsDay() throws {
        // Arrange
        let (journal, sam) = try Self.journal([Self.monday8PM, Self.monday1140PMInLosAngeles])

        // Act
        let read = try DaysToShare.read(
            .chosen(first: Self.monday, last: Self.monday + Self.day), for: sam, from: journal,
            at: Self.monday + 3 * Self.day, calendar: Self.newYork)

        // Assert
        #expect(read.notes.map(\.day) == [Self.monday])
        #expect(read.notes.map(\.text) == ["first late"])
    }

    /// Each sitting starts from its day's earlier sittings, else from the
    /// latest earlier day held, by the day each counts for: Monday's late
    /// one from Monday's first, 80; Tokyo's, Wednesday there, from
    /// Tuesday's 85, held in Los Angeles three hours later; and that one
    /// from Monday's 90, passing over Tokyo's Wednesday.
    @Test func aSittingStartsFromTheLatestEarlierDayHeld() throws {
        // Arrange
        let tokyo = Sitting(
            start: Date(timeIntervalSince1970: 1_796_166_000), zone: "Asia/Tokyo", bpm: 95,
            note: "Tokyo")
        let losAngeles = Sitting(
            start: Date(timeIntervalSince1970: 1_796_176_800), zone: "America/Los_Angeles",
            bpm: 85, note: "Los Angeles")
        let (journal, sam) = try Self.journal([
            Self.monday8PM, Self.monday1140PMInLosAngeles, tokyo, losAngeles,
        ])

        // Act
        let report = try PracticeReport.make(
            from: journal, for: sam, in: DateInterval(start: Self.monday, duration: 3 * Self.day),
            cleanInARow: 5, calendar: Self.newYork)

        // Assert: in the order begun
        #expect(report.sessions.map(\.note) == ["first", "late", "Tokyo", "Los Angeles"])
        #expect(report.sessions.map { $0.steps.first?.lastHeldBPM } == [nil, 80, 85, 90])
    }
}
