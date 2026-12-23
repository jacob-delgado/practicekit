import Foundation
import PracticeVocabulary
import Quiz
import Testing

struct QuizRatingTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_000_000)

    private static func record(
        _ topic: QuizTopic, _ rank: QuizRank, _ outcome: QuizOutcome, day: Int = 0, order: Int = 0
    ) -> QuizAnswerRecord {
        QuizAnswerRecord(
            day: monday + Double(day) * 86_400, order: order, questionID: "q\(day)-\(order)",
            topic: topic, rank: rank, outcome: outcome, seconds: 8)
    }

    @Test func anUnansweredQuestionDoesNotMoveTheRating() {
        // Arrange
        let history = [Self.record(.chords, .beginner, .unanswered)]

        // Act
        let standing = QuizRating.standings(from: history)[.chords]

        // Assert
        #expect(standing == QuizStanding.start)
    }

    @Test func eachDayKeepsEveryTopicsRatingAtItsEndForTheChart() {
        // Arrange: chords right on day 0, then wrong on day 1
        let history = [
            Self.record(.chords, .beginner, .right, day: 0),
            Self.record(.chords, .beginner, .wrong, day: 1),
        ]

        // Act
        let days = QuizRating.history(from: history)

        // Assert
        #expect(days.count == 2)
        #expect(days[0].ratings[.chords] == 824)
        #expect((days[1].ratings[.chords] ?? 0) < 824)
        #expect(days[1].ratings[.fretboard] == 800)
    }

    @Test(arguments: [
        (ratings: [820, 1_240, 905], domain: 700.0...1_300),
        (ratings: [650, 1_510], domain: 600.0...1_600),
        (ratings: [], domain: 700.0...1_000),
    ])
    func everyTopicsChartSharesOneScale(ratings: [Double], domain: ClosedRange<Double>) {
        // Act
        let scale = QuizRating.chartDomain(ratings)

        // Assert: from Beginner's top at least to Developing's start, in
        // hundreds, around every topic's ratings, so equal slopes are
        // equal changes
        #expect(scale == domain)
    }
}
