import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// Every day a person practiced, read newest first a span of days at a
/// time (`Journal.everyPracticeDay(of:between:)`), as the streak counts
/// them: the days the whole history's practice days are.
@MainActor
struct PracticeDaysReadTests {
    /// Friday, December 4, 2026, 00:00 UTC.
    private static let first = Date(timeIntervalSince1970: 1_796_342_400)
    private static let song = SongID()

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// An hour into day `number`, from the first.
    private static func at(_ number: Int) -> Date {
        first + Double(number) * 86_400 + 3_600
    }

    /// A session of `person`'s on day `number`, ten minutes long, all of
    /// it tuning when `onlyTuned`; left running when not `ended`.
    private static func session(
        _ journal: Journal, _ person: Person, on number: Int, onlyTuned: Bool = false,
        ended: Bool = true
    ) throws {
        let session = try journal.startSession(
            for: person, song: song, steps: [(.tune, 1), (.song, 9)], at: at(number),
            calendar: calendar)
        guard ended else { return }
        try journal.end(
            session, as: .finished, at: at(number) + 600,
            measured: .init(
                pausedSeconds: 0, tuningSeconds: onlyTuned ? 600 : 60, stepSeconds: [60, 540]))
    }

    /// The practice days of `person`'s history as the journal's days read
    /// counts them, over every day kept.
    private static func shipped(_ journal: Journal, _ person: Person) throws -> Set<DayNumber> {
        Set(
            try journal.practiceDays(
                for: person, in: DateInterval(start: .distantPast, end: .distantFuture),
                calendar: calendar
            ).keys)
    }

    @Test func everyKindOfPracticeDayIsReadAndNothingElse() async throws {
        // Arrange: Sam's sessions on days 0 and 9, one that only tuned on
        // day 1, one still running on day 2, a play counted as practice
        // on day 3 and one not on day 4, a lesson on day 5; Alex's
        // session on day 6
        let journal = try Journal.inMemory(knowing: Self.song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let alex = try journal.addPerson(named: "Alex", role: .student)
        try Self.session(journal, sam, on: 0)
        try Self.session(journal, sam, on: 9)
        try Self.session(journal, sam, on: 1, onlyTuned: true)
        try Self.session(journal, sam, on: 2, ended: false)
        let counted = try #require(
            try journal.recordPlay(
                of: Self.song, for: sam, from: Self.at(3), seconds: 900, calendar: Self.calendar))
        try journal.countAsPractice(counted)
        try journal.recordPlay(
            of: Self.song, for: sam, from: Self.at(4), seconds: 900, calendar: Self.calendar)
        try journal.setLessonDay(true, on: Self.at(5), for: sam, calendar: Self.calendar)
        try Self.session(journal, alex, on: 6)

        // Act
        let days = try await journal.everyPracticeDay(of: sam)

        // Assert
        let practiced: [Int] = [0, 3, 5, 9]
        #expect(days == Set(practiced.map { DayNumber(Self.at($0), in: Self.calendar) }))
        #expect(try days == Self.shipped(journal, sam))
    }

    @Test func aLongHistoryIsReadWholeInSlices() async throws {
        // Arrange: three years of practice every other day
        let journal = try Journal.uncheckedInMemory(knowing: Self.song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for number in stride(from: 0, to: 3 * 365, by: 2) {
            try Self.session(journal, sam, on: number)
        }
        var slices = 0

        // Act
        let days = try await journal.everyPracticeDay(of: sam) { slices += 1 }

        // Assert
        #expect(days.count == 548)
        #expect(try days == Self.shipped(journal, sam))
        #expect(slices > 1)
    }

    @Test func aReadWhoseTaskIsCancelledEnds() async throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: Self.song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.session(journal, sam, on: 0)
        let read = Task { try await journal.everyPracticeDay(of: sam) }

        // Act
        read.cancel()

        // Assert
        await #expect(throws: CancellationError.self) { try await read.value }
    }
}
