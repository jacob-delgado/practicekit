import Foundation
import Journal
import PracticeVocabulary
import Testing

/// A session counts toward its day only with practice in it: one that
/// only tuned makes no practice day, for the Journal page's days, the
/// streak and the week's marks, the blocks, or the first day practiced.
@MainActor
struct TuneOnlyDayTests {
    /// Friday, December 4, 2026, 00:00 UTC.
    private static let friday = Date(timeIntervalSince1970: 1_796_342_400)
    private static let day = 86_400.0

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// Every day from Friday through the next three weeks.
    private static let weeks = DateInterval(start: friday, duration: 21 * day)

    /// A session of `person`'s at `start` that tunes for three minutes,
    /// then plays the song for `songMinutes`, and ends.
    private static func practice(
        _ journal: Journal, _ person: Person, at start: Date, songMinutes: Double
    ) throws {
        let session = try journal.startSession(
            for: person, song: nil, steps: [(.tune, 2), (.song, 10)], at: start,
            calendar: calendar)
        let end = start + 180 + songMinutes * 60
        try journal.end(
            session, as: .stopped, at: end,
            measured: .init(pausedSeconds: 0, tuningSeconds: 180, stepSeconds: [nil, nil]))
    }

    @Test func aSessionThatOnlyTunedMakesNoPracticeDay() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        try Self.practice(journal, sam, at: Self.friday + 43_200, songMinutes: 0)

        // Assert
        #expect(try journal.practiceDays(for: sam, in: Self.weeks, calendar: Self.calendar) == [:])
        #expect(try journal.days(for: sam, in: Self.weeks, calendar: Self.calendar).isEmpty)
    }

    @Test func aDayWithPracticeLeavesOutItsSessionThatOnlyTuned() throws {
        // Arrange: a sitting that only tuned, then one of twelve minutes
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(journal, sam, at: Self.friday + 36_000, songMinutes: 0)

        // Act
        try Self.practice(journal, sam, at: Self.friday + 43_200, songMinutes: 12)

        // Assert
        let days = try journal.days(for: sam, in: Self.weeks, calendar: Self.calendar)
        #expect(days.map(\.sessions.count) == [1])
        #expect(days.map(\.kind) == [.full])
    }

    @Test func theFirstDayPracticedIsTheFirstWithPractice() throws {
        // Arrange: Friday only tuned, Sunday practiced
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(journal, sam, at: Self.friday + 43_200, songMinutes: 0)
        try Self.practice(journal, sam, at: Self.friday + 2 * Self.day + 43_200, songMinutes: 5)

        // Act
        let first = try journal.firstPracticeDay(
            of: sam, before: Self.weeks.end, calendar: Self.calendar)

        // Assert
        #expect(first == DayNumber(Self.friday + 2 * Self.day, in: Self.calendar))
    }

    @Test func blocksCountFromTheFirstDayPracticed() async throws {
        // Arrange: Friday only tuned, Sunday practiced, read the next
        // Saturday, six days on from Sunday and eight from Friday
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.practice(journal, sam, at: Self.friday + 43_200, songMinutes: 0)
        try Self.practice(journal, sam, at: Self.friday + 2 * Self.day + 43_200, songMinutes: 5)
        let saturday = Self.friday + 8 * Self.day + 43_200

        // Act
        let position = try journal.blockPosition(
            for: sam, at: saturday, blockWeeks: 4, calendar: Self.calendar)
        let weeks = try await journal.blockWeeks(
            for: sam, at: saturday, blockWeeks: 4, goalDays: 3, inARow: 3,
            calendar: Self.calendar)

        // Assert: still the first week, which begins on Sunday
        #expect(position == BlockPosition(block: 1, week: 1))
        #expect(weeks.first?.start == Self.friday + 2 * Self.day)
    }
}
