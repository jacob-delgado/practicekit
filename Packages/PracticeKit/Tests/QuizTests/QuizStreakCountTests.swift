import Foundation
import PracticeVocabulary
import Quiz
import Testing

/// The quiz streak is counted once both parts of its days are read, the
/// last 30 days with the quiz's open and the days before them apart, and
/// shows nothing until then: never a streak of 0 days for a person with
/// years of quizzes.
struct QuizStreakCountTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }

    private static let monday = Date(timeIntervalSince1970: 1_795_996_800)

    /// The day `offset` after Monday.
    private static func day(_ offset: Int) -> DayNumber {
        DayNumber(monday + Double(offset) * 86_400, in: calendar)
    }

    /// The quiz days `offsets` after Monday, each scored `score`.
    private static func scores(_ offsets: Range<Int>, score: Int = 7) -> [DayNumber: Int] {
        Dictionary(uniqueKeysWithValues: offsets.map { (day($0), score) })
    }

    /// The first of the 30 days the quiz's open reads, in these tests.
    private static let first = day(5)

    @Test(arguments: [QuizStreakCount.unread, .reading(before: first)])
    func nothingIsShownUntilTheDaysBeforeAreRead(count: QuizStreakCount) {
        // Act
        let shown = count.shown(recent: Self.scores(5..<7), from: Self.first, today: Self.day(6))

        // Assert
        #expect(shown == .counting)
    }

    @Test func theStreakCountsTheDaysBeforeAndTheRecentOnesOnceBothAreRead() throws {
        // Arrange
        let reading = QuizStreakCount.reading(before: Self.first)

        // Act
        let count = try reading.read(Self.scores(0..<5), before: Self.first)

        // Assert
        let shown = count.shown(recent: Self.scores(5..<7), from: Self.first, today: Self.day(6))
        #expect(shown == .counted(QuizScoring.Streak(current: 7, longest: 7, perfect: 0)))
        #expect(!count.needsReading(before: Self.first))
    }

    /// A day under way as the open read it, ended before the days before
    /// were read, is in both parts.
    @Test func aDayInBothPartsCountsItsHigherScore() throws {
        // Arrange
        let count = try QuizStreakCount.reading(before: Self.first)
            .read([Self.day(4): 10], before: Self.first)

        // Act
        let shown = count.shown(
            recent: [Self.day(4): 6, Self.day(5): 9], from: Self.first, today: Self.day(5))

        // Assert
        #expect(shown == .counted(QuizScoring.Streak(current: 2, longest: 2, perfect: 1)))
    }

    @Test func aFailedReadIsSaidAndReadAgain() throws {
        // Arrange
        let reading = QuizStreakCount.reading(before: Self.first)

        // Act
        let count = try reading.failed(before: Self.first)

        // Assert
        let shown = count.shown(recent: Self.scores(5..<7), from: Self.first, today: Self.day(6))
        #expect(shown == .unavailable)
        #expect(count.needsReading(before: Self.first))
    }

    /// The 30 days moved on, as the quiz stays open past midnight: the days
    /// before the new first are read again, and nothing shows meanwhile.
    @Test func daysReadBeforeAnotherFirstDayAreReadAgain() throws {
        // Arrange
        let count = try QuizStreakCount.reading(before: Self.day(4))
            .read(Self.scores(0..<4), before: Self.day(4))

        // Act
        let shown = count.shown(recent: Self.scores(5..<7), from: Self.first, today: Self.day(6))

        // Assert
        #expect(shown == .counting)
        #expect(count.needsReading(before: Self.first))
    }

    @Test func aReadANewerOneTookOverIsDropped() {
        // Arrange
        let reading = QuizStreakCount.reading(before: Self.first)

        // Act & Assert
        #expect(throws: QuizStreakCount.Superseded.self) {
            try reading.read(Self.scores(0..<4), before: Self.day(4))
        }
        #expect(throws: QuizStreakCount.Superseded.self) {
            try reading.failed(before: Self.day(4))
        }
    }

    @Test func aDayReadTwiceInOnePartKeepsItsHigherScore() {
        // Act
        let scores = QuizStreakCount.scores([(Self.day(0), 4), (Self.day(0), 9), (Self.day(1), 2)])

        // Assert
        #expect(scores == [Self.day(0): 9, Self.day(1): 2])
    }
}
