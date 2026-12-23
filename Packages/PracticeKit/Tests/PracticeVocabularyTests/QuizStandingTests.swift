import PracticeVocabulary
import Testing

/// A topic's standing: the rating step the quiz and the journal both
/// take.
struct QuizStandingTests {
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
}
