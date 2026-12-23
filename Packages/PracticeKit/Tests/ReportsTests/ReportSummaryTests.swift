import Foundation
import Journal
import PracticeVocabulary
import Reports
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// The days of a report at a glance, at the top of a review.
@MainActor
struct ReportSummaryTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let week = DateInterval(start: monday - 86_400, duration: 8 * 86_400)

    /// One sitting on Song A: when it started, the minutes planned and
    /// practiced, how its cold run went, the minute of G→C changes it
    /// timed, and how it felt.
    private struct Sitting {
        enum ColdRun { case clean, missed, none }

        let start: Date
        let planned: Int, practiced: Int
        var coldRun = ColdRun.clean
        var changes: Int?
        var feeling: PracticeSession.Feeling?
    }

    /// Saves `sitting` for `person`: a song step with its cold run, if it
    /// had one, and a clean rep, then a chord changes step.
    private static func practice(
        _ sitting: Sitting, in journal: Journal, for person: Person,
        calendar: Calendar = Self.calendar
    )
        throws
    {
        let start = sitting.start
        let session = try journal.startSession(
            for: person, song: songA,
            steps: [(.song, sitting.planned / 2), (.chordChanges, sitting.planned / 2)],
            at: start, calendar: calendar)
        let song = session.orderedSteps[0]
        if sitting.coldRun != .none {
            try journal.recordRep(
                clean: sitting.coldRun == .clean, coldRun: true, tempo: .song(atBPM: 70), in: song,
                at: start + 30)
        }
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 72), in: song, at: start + 60)
        let drill = session.orderedSteps[1]
        try journal.enter(drill, at: start + 120)
        if let changes = sitting.changes {
            try journal.recordChanges(
                changes, of: "G→C", in: songA, for: person, at: start + 150)
        }
        try journal.leave(drill, at: start + 200)
        try journal.finish(session, at: start + Double(sitting.practiced) * 60, pausedSeconds: 0)
        try journal.rate(session, feeling: sitting.feeling, note: "")
    }

    @Test func theSummarySaysTheDaysColdRunsChangesAndFeelings() throws {
        // Arrange: two sittings on Monday, one each on Tuesday and Wednesday
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let sittings = [
            Sitting(
                start: Self.monday, planned: 20, practiced: 18, changes: 18, feeling: .tooHard),
            Sitting(
                start: Self.monday + 3_600, planned: 10, practiced: 10, coldRun: .none,
                feeling: .tooHard),
            Sitting(start: Self.monday + 86_400, planned: 10, practiced: 10, coldRun: .missed),
            Sitting(
                start: Self.monday + 2 * 86_400, planned: 20, practiced: 15, changes: 26,
                feeling: .aboutRight),
        ]
        for sitting in sittings { try Self.practice(sitting, in: journal, for: sam) }
        let report = try PracticeReport.make(
            from: journal, for: sam, in: Self.week, calendar: Self.calendar)

        // Act
        let summary = report.summary()

        // Assert
        #expect(
            summary == [
                "Practiced on 3 days: 53 of 60 minutes",
                "Cold runs clean: 2 of 3",
                "Chord changes in a minute, G→C: first 18, best 26, last 26",
                "Felt: 2 too hard, 1 about right",
            ])
    }

    @Test func aDayThatOnlyTunedIsNoDayPracticed() throws {
        // Arrange: Monday practiced, Tuesday only tuned
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(
            Sitting(start: Self.monday, planned: 10, practiced: 10), in: journal, for: sam)
        let tuned = try journal.startSession(
            for: sam, song: songA, steps: [(.tune, 2), (.song, 8)], at: Self.monday + 86_400,
            calendar: Self.calendar)
        try journal.end(
            tuned, as: .stopped, at: Self.monday + 86_400 + 120,
            measured: .init(pausedSeconds: 0, tuningSeconds: 120, stepSeconds: [nil, nil]))
        let report = try PracticeReport.make(
            from: journal, for: sam, in: Self.week, calendar: Self.calendar)

        // Act
        let summary = report.summary()

        // Assert
        #expect(summary.first?.hasPrefix("Practiced on 1 day: 10 of ") == true)
    }

    @Test func aChangeTimedOnceSaysItsOneMinute() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(
            Sitting(start: Self.monday, planned: 10, practiced: 10, changes: 21), in: journal,
            for: sam)
        let report = try PracticeReport.make(
            from: journal, for: sam, in: Self.week, calendar: Self.calendar)

        // Act
        let summary = report.summary()

        // Assert: one day, no feelings said
        #expect(
            summary == [
                "Practiced on 1 day: 10 of 10 minutes",
                "Cold runs clean: 1 of 1",
                "Chord changes in a minute, G→C: 21",
            ])
    }

    @Test func aChangeSaysItsBestMinuteAsWellAsItsFirstAndLast() throws {
        // Arrange: G→C timed at 18, then 22, then 19
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for (day, changes) in [18, 22, 19].enumerated() {
            try Self.practice(
                Sitting(
                    start: Self.monday + Double(day) * 86_400, planned: 10, practiced: 10,
                    changes: changes),
                in: journal, for: sam)
        }
        let report = try PracticeReport.make(
            from: journal, for: sam, in: Self.week, calendar: Self.calendar)

        // Act
        let summary = report.summary()

        // Assert: the best, which the minute's drill tracks, not hidden
        #expect(summary.contains("Chord changes in a minute, G→C: first 18, best 22, last 19"))
    }

    @Test func theMinutesAreAddedBeforeTheyAreRounded() throws {
        // Arrange: four sittings of seven and a half minutes each
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for sitting in 0..<4 {
            let start = Self.monday + Double(sitting) * 3_600
            let session = try journal.startSession(
                for: sam, song: songA, steps: [(.song, 10)], at: start, calendar: Self.calendar)
            try journal.finish(session, at: start + 450, pausedSeconds: 0)
        }
        let report = try PracticeReport.make(
            from: journal, for: sam, in: Self.week, calendar: Self.calendar)

        // Act
        let summary = report.summary()

        // Assert: 30 minutes, not four 8s
        #expect(summary.first == "Practiced on 1 day: 30 of 40 minutes")
    }

    @Test func theDaysAreTheOnesThePersonPracticedOnWhereTheyLive() throws {
        // Arrange: sittings at 10 PM and 2 AM in Auckland, one day in UTC
        let auckland = try #require(TimeZone(identifier: "Pacific/Auckland"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = auckland
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for start in [Self.monday - 3 * 3_600, Self.monday + 3_600] {
            try Self.practice(
                Sitting(start: start, planned: 10, practiced: 10, coldRun: .none), in: journal,
                for: sam, calendar: calendar)
        }

        // Act: the week from Monday's start in Auckland
        let report = try PracticeReport.make(
            from: journal, for: sam,
            in: DateInterval(
                start: calendar.startOfDay(for: Self.monday - 3 * 3_600), duration: 7 * 86_400),
            calendar: calendar)

        // Assert: two days, whatever the reviewer's time zone
        #expect(report.calendar.timeZone == auckland)
        #expect(report.summary().first == "Practiced on 2 days: 20 of 20 minutes")
    }

    @Test func daysWithNoSessionHaveNothingToSum() throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let report = try PracticeReport.make(from: journal, for: sam, in: Self.week)

        // Act
        let summary = report.summary()

        // Assert
        #expect(summary.isEmpty)
    }
}
