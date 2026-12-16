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

    @Test func aRightAnswerRaisesTheRatingAndAMissLowersIt() {
        // Arrange
        let start = QuizStanding.start

        // Act
        let right = start.answering(.beginner, right: true)
        let wrong = start.answering(.beginner, right: false)

        // Assert: at an even match each moves by half of K, 48
        #expect(right.rating == 824)
        #expect(wrong.rating == 776)
    }

    @Test func aHardQuestionRightCountsForMoreThanAnEasyOne() {
        // Arrange
        let start = QuizStanding.start

        // Act
        let easy = start.answering(.beginner, right: true).rating - start.rating
        let hard = start.answering(.advanced, right: true).rating - start.rating

        // Assert
        #expect(hard > easy)
    }

    @Test func missingAnEasyQuestionCostsMoreThanMissingAHardOne() {
        // Arrange
        let start = QuizStanding.start

        // Act
        let easy = start.rating - start.answering(.beginner, right: false).rating
        let hard = start.rating - start.answering(.advanced, right: false).rating

        // Assert
        #expect(easy > hard)
    }

    @Test func theRatingSettlesAfterTwentyAnswers() {
        // Arrange
        let settled = QuizStanding(rating: 800, answered: 20, best: .beginner)

        // Act
        let moved = settled.answering(.beginner, right: true).rating - 800

        // Assert: K drops from 48 to 32
        #expect(moved == 16)
    }

    @Test(arguments: [
        (899.0, QuizRank.beginner), (900, .developing), (1_299, .intermediate), (1_300, .advanced),
        (1_500, .expert),
    ])
    func ratingsFallInBands(rating: Double, rank: QuizRank) {
        // Act & Assert
        #expect(QuizStanding.band(rating) == rank)
    }

    @Test func theRanksReadInOrderOfSkill() {
        // Act
        let titles = QuizRank.allCases.map(\.title)

        // Assert: no two names a guitarist reads as the same level
        #expect(titles == ["Beginner", "Developing", "Intermediate", "Advanced", "Expert"])
    }

    @Test func aBadDayDropsTheShownRankOneAtMost() {
        // Arrange: once Advanced, now rated like a Beginner
        let standing = QuizStanding(rating: 820, answered: 80, best: .advanced)

        // Act & Assert
        #expect(standing.rank == .intermediate)
    }

    @Test func theNextQuestionIsPickedNearTheRating() {
        // Arrange
        var standing = QuizStanding.start

        // Act: right after right
        let before = standing.nextRank
        for _ in 0..<12 { standing = standing.answering(standing.nextRank, right: true) }

        // Assert: harder questions come once it keeps being right
        #expect(before == .beginner)
        #expect(standing.nextRank > .beginner)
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
