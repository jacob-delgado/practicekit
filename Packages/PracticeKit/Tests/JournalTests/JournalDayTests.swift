import Foundation
import Journal
import Testing

@MainActor
struct JournalDayTests {
    private static let start = Date(timeIntervalSince1970: 1_796_342_400)  // a Friday, 00:00 UTC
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
            for: person, song: nil, steps: [(.song, 10)], at: date, calendar: calendar)
        let step = try #require(session.orderedSteps.first)
        for (index, rep) in reps.enumerated() {
            try journal.recordRep(
                clean: rep.0, coldRun: rep.1, tempo: .unmeasured, in: step,
                at: date + Double(index + 1))
        }
        try journal.finish(session, at: date + seconds, pausedSeconds: 0)
    }

    @Test func daysAddUpTheirSessionsNewestFirst() throws {
        // Arrange
        let journal = try Journal.inMemory()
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
        let journal = try Journal.inMemory()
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
        let journal = try Journal.inMemory()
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
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(journal, sam, at: Self.start + 600, seconds: 60)

        // Act
        let position = try journal.blockPosition(
            for: sam, at: Self.start + daysLater * Self.day, blockWeeks: 12, calendar: Self.calendar
        )

        // Assert
        #expect(position == BlockPosition(block: block, week: week))
    }

    @Test(arguments: [
        (0.0, JournalDay.Kind?.none, CalendarDay.When.today, CalendarDay.Mark.none, "no practice"),
        (0.0, .short, .today, .short, "short practice"),
        (1.0, nil, .toCome, .hidden, "still to come"),
        (6.0, nil, .toCome, .hidden, "still to come"),
        (-1.0, nil, .past, .none, "no practice"),
        (-1.0, .full, .past, .full, "practiced"),
    ])
    func aCalendarDaySaysWhetherItIsTodayGoneOrToCome(
        daysAway: Double, practice: JournalDay.Kind?, when: CalendarDay.When,
        mark: CalendarDay.Mark, meaning: String
    ) {
        // Arrange: Friday at 10 AM, its days at their start
        let now = Self.start + 10 * 3_600

        // Act
        let day = CalendarDay(
            on: Self.start + daysAway * Self.day, practice: practice, isLesson: false,
            historyBegan: nil, at: now, calendar: Self.calendar)

        // Assert
        #expect(day.when == when)
        #expect(day.mark == mark)
        #expect(day.meaning == meaning)
    }

    /// A lesson day counts as a full day, as the block and the streak
    /// count it, so its mark is a full day's and it never reads as no
    /// practice; the practice it had, if any, is said first.
    @Test(arguments: [
        (JournalDay.Kind?.none, "lesson day, counts as a full day"),
        (.short, "short practice, lesson day, counts as a full day"),
        (.full, "practiced, lesson day"),
    ])
    func aLessonDayIsMarkedAndReadAsAFullDay(practice: JournalDay.Kind?, meaning: String) {
        // Arrange: yesterday, from Friday at 10 AM
        let now = Self.start + 10 * 3_600

        // Act
        let day = CalendarDay(
            on: Self.start - Self.day, practice: practice, isLesson: true, historyBegan: nil,
            at: now, calendar: Self.calendar)

        // Assert
        #expect(day.mark == .full)
        #expect(day.meaning == meaning)
    }

    /// A day before the person's history began, at 3 PM two days ago, has
    /// no mark, as a day still to come has none: an empty ring would read
    /// as a day missed by someone not using the app yet. Practice or a
    /// lesson that day still shows.
    @Test(arguments: [
        (-3.0, JournalDay.Kind?.none, false, CalendarDay.Mark.hidden, "before you started"),
        (-2.0, nil, false, .none, "no practice"),
        (-1.0, nil, false, .none, "no practice"),
        (-3.0, .short, false, .short, "short practice"),
        (-3.0, nil, true, .full, "lesson day, counts as a full day"),
    ])
    func aDayBeforeTheHistoryBeganHasNoMark(
        daysAway: Double, practice: JournalDay.Kind?, isLesson: Bool, mark: CalendarDay.Mark,
        meaning: String
    ) {
        // Arrange: Friday at 10 AM; the history began Wednesday at 3 PM
        let now = Self.start + 10 * 3_600
        let began = Self.start - 2 * Self.day + 15 * 3_600

        // Act
        let day = CalendarDay(
            on: Self.start + daysAway * Self.day, practice: practice, isLesson: isLesson,
            historyBegan: began, at: now, calendar: Self.calendar)

        // Assert
        #expect(day.when == .past)
        #expect(day.mark == mark)
        #expect(day.meaning == meaning)
    }

    @Test func beforeTheFirstPracticeThereIsNoBlock() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let position = try journal.blockPosition(for: sam, at: Self.start, blockWeeks: 12)

        // Assert
        #expect(position == nil)
    }
}
