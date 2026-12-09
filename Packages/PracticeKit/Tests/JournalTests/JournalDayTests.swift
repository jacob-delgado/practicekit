import Foundation
import Journal
import Testing

@MainActor
struct JournalDayTests {
    private static let start = Date(timeIntervalSince1970: 1_796_342_400)  // a Monday, 00:00 UTC
    private static let day = 86_400.0

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private static func practice(
        _ journal: Journal, _ person: Person, at date: Date, seconds: Double,
        reps: [(Bool, Bool)] = []
    ) throws {
        let session = try journal.startSession(
            for: person, plannedMinutes: 10, songPath: nil, steps: [("song", 10)], at: date)
        let step = try #require(session.orderedSteps.first)
        for (index, rep) in reps.enumerated() {
            try journal.recordRep(
                clean: rep.0, coldRun: rep.1, tempoBPM: nil, in: step, at: date + Double(index + 1))
        }
        try journal.finish(session, at: date + seconds, pausedSeconds: 0)
    }

    @Test func daysAddUpTheirSessionsNewestFirst() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(journal, sam, at: Self.start + 3_600, seconds: 300)
        try Self.practice(journal, sam, at: Self.start + 7_200, seconds: 420)
        try Self.practice(journal, sam, at: Self.start + 2 * Self.day, seconds: 120)

        // Act
        let days = try journal.days(
            for: sam, in: DateInterval(start: Self.start, duration: 7 * Self.day),
            calendar: Self.calendar)

        // Assert
        #expect(days.map(\.day) == [Self.start + 2 * Self.day, Self.start])
        #expect(days.last?.practicedSeconds == 720)
        #expect(days.map(\.kind) == [.short, .full])
    }

    @Test(arguments: [(0.0, JournalDay.Kind.full), (-1.0, .short)])
    func aDayIsFullFromItsFullDayMinutes(secondsAround: Double, kind: JournalDay.Kind) throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let fullDay = Double(JournalDay.fullDayMinutes * 60)
        try Self.practice(journal, sam, at: Self.start, seconds: fullDay + secondsAround)

        // Act
        let day = try #require(
            try journal.days(
                for: sam, in: DateInterval(start: Self.start, duration: Self.day),
                calendar: Self.calendar
            )
            .first)

        // Assert
        #expect(day.kind == kind)
    }

    @Test func repsAreCountedWithoutTheColdRun() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(
            journal, sam, at: Self.start, seconds: 600,
            reps: [(false, true), (true, false), (true, false), (false, false)])

        // Act
        let day = try #require(
            try journal.days(
                for: sam, in: DateInterval(start: Self.start, duration: Self.day),
                calendar: Self.calendar
            )
            .first)

        // Assert
        #expect(day.cleanReps == 2)
        #expect(day.missedReps == 1)
    }

    @Test(arguments: [(0.0, 1, 1), (6.0, 1, 1), (7.0, 1, 2), (83.0, 1, 12), (84.0, 2, 1)])
    func blocksAreTwelveWeeksFromTheFirstDayPracticed(
        daysLater: Double, block: Int, week: Int
    ) throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(journal, sam, at: Self.start + 600, seconds: 60)

        // Act
        let position = try journal.blockPosition(
            for: sam, at: Self.start + daysLater * Self.day, blockWeeks: 12, calendar: Self.calendar
        )

        // Assert
        #expect(position == BlockPosition(block: block, week: week))
    }

    @Test func beforeTheFirstPracticeThereIsNoBlock() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let position = try journal.blockPosition(for: sam, at: Self.start, blockWeeks: 12)

        // Assert
        #expect(position == nil)
    }

    /// A week whose first practice is its Tuesday, full, then a short
    /// Thursday, seen on its Friday.
    private static var firstWeek: (PracticeWeek, [Date]) {
        let days = (0..<7).map { start + Double($0) * day }
        let week = PracticeWeek(
            days: days, practice: [days[1]: .full, days[3]: .short],
            firstPracticeDay: days[1], today: days[4])
        return (week, days)
    }

    @Test(arguments: [
        (0, PracticeWeek.Mark.beforeStart), (1, .full), (2, .rest), (3, .short), (4, .ahead),
        (6, .ahead),
    ])
    func aDayIsMarkedFromTheFirstPracticeOn(_ offset: Int, _ mark: PracticeWeek.Mark) {
        // Arrange
        let (week, days) = Self.firstWeek

        // Act
        let marked = week.mark(of: days[offset])

        // Assert
        #expect(marked == mark)
    }

    @Test func aDayMissedAfterAnEarlierWeeksPracticeIsARestDay() {
        // Arrange: practiced the week before, nothing yet this week
        let days = (0..<7).map { Self.start + Double($0) * Self.day }
        let week = PracticeWeek(
            days: days, practice: [:], firstPracticeDay: Self.start - 3 * Self.day,
            today: days[2])

        // Act
        let marks = days.prefix(2).map(week.mark)

        // Assert
        #expect(marks == [.rest, .rest])
    }

    @Test func aWeekCountsItsPracticeDays() {
        // Arrange
        let (week, _) = Self.firstWeek

        // Act
        let count = week.practicedDays

        // Assert
        #expect(count == 2)
    }
}
