import Foundation
import Journal
import Testing

@MainActor
struct BlockWeeksTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_342_400)  // 2026-12-07 00:00 UTC
    private static let day = 86_400.0

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// A finished session on Song A at `date` lasting `minutes`, with one
    /// clean rep at `bpm` in a step of `kind`.
    private static func practice(
        _ journal: Journal, _ person: Person, at date: Date, minutes: Double, bpm: Int? = nil,
        kind: String = "song"
    ) throws {
        let session = try journal.startSession(
            for: person, plannedMinutes: 10, songPath: "Song A", steps: [(kind, 10)], at: date)
        if let bpm, let step = session.orderedSteps.first {
            try journal.recordRep(
                clean: true, coldRun: false, tempoBPM: bpm, in: step, at: date + 1)
        }
        try journal.finish(session, at: date + minutes * 60, pausedSeconds: 0)
    }

    @Test func eachWeekOfTheBlockCountsItsDaysAndKeepsItsBestTempo() throws {
        // Arrange: week 1 has a full day at 80 and a short day at 90; week 2
        // has five full days, meeting a five-day goal
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(journal, sam, at: Self.monday + 3_600, minutes: 20, bpm: 80)
        try Self.practice(journal, sam, at: Self.monday + Self.day + 3_600, minutes: 5, bpm: 90)
        for offset in 7..<12 {
            try Self.practice(
                journal, sam, at: Self.monday + Double(offset) * Self.day + 3_600, minutes: 15)
        }

        // Act: in week 2
        let weeks = try journal.blockWeeks(
            for: sam, at: Self.monday + 9 * Self.day, blockWeeks: 12, goalDays: 5,
            calendar: Self.calendar)

        // Assert: twelve weeks from the block's start; the rest empty
        #expect(weeks.count == 12)
        #expect(
            weeks[0]
                == BlockWeek(
                    number: 1, start: Self.monday, fullDays: 1, shortDays: 1,
                    bestScaleTempo: nil, bestSongTempo: 90, metGoal: false))
        #expect(
            weeks[1]
                == BlockWeek(
                    number: 2, start: Self.monday + 7 * Self.day, fullDays: 5, shortDays: 0,
                    bestScaleTempo: nil, bestSongTempo: nil, metGoal: true))
        #expect(weeks[2].fullDays == 0 && weeks[2].bestSongTempo == nil && !weeks[2].metGoal)
    }

    @Test func aWeeksBestScaleAndSongTemposAreKeptApart() throws {
        // Arrange: in one week a warm-up at 100, a scale at 80, the song at
        // 92 and with eyes closed at 94, and a review of an older song at 120
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let reps = [
            ("warmUp", 100), ("scale", 80), ("song", 92), ("eyesClosed", 94), ("review", 120),
        ]
        for (offset, rep) in reps.enumerated() {
            try Self.practice(
                journal, sam, at: Self.monday + Double(offset) * 3_600, minutes: 10, bpm: rep.1,
                kind: rep.0)
        }

        // Act
        let week = try #require(
            try journal.blockWeeks(
                for: sam, at: Self.monday + Self.day, blockWeeks: 12, goalDays: 5,
                calendar: Self.calendar
            ).first)

        // Assert: each figure its own; the warm-up and the review in neither
        #expect(week.bestScaleTempo == 80)
        #expect(week.bestSongTempo == 94)
    }

    @Test func lessonDaysCountAsFullDaysTowardTheGoal() throws {
        // Arrange: three full days of practice and two lesson days in week 1
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for offset in 0..<3 {
            try Self.practice(
                journal, sam, at: Self.monday + Double(offset) * Self.day + 3_600, minutes: 15)
        }
        for offset in 3..<5 {
            try journal.setLessonDay(
                true, on: Self.monday + Double(offset) * Self.day, for: sam,
                calendar: Self.calendar)
        }

        // Act
        let weeks = try journal.blockWeeks(
            for: sam, at: Self.monday + 5 * Self.day, blockWeeks: 12, goalDays: 5,
            calendar: Self.calendar)

        // Assert
        #expect(weeks.first?.fullDays == 5 && weeks.first?.shortDays == 0)
        #expect(weeks.first?.metGoal == true)
    }

    @Test func thereIsNoBlockBeforeTheFirstSession() throws {
        // Arrange
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act & Assert
        #expect(
            try journal.blockWeeks(
                for: sam, at: Self.monday, blockWeeks: 12, goalDays: 5, calendar: Self.calendar
            ).isEmpty)
    }
}
