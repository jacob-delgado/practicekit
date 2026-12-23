import PracticeVocabulary
import Quiz
import Testing

/// A topic's rating said in words against the ranks, never in the points
/// that mean nothing to a novice.
struct QuizRatingWordsTests {
    private static func standing(_ rating: Double, best: QuizRank) -> QuizStanding {
        QuizStanding(rating: rating, answered: 40, best: best)
    }

    @Test(arguments: [
        // Within Developing, toward the next rank.
        (
            before: 1_000.0, after: 1_043.0, best: QuizRank.developing,
            said: "Up today, nearer Intermediate"
        ),
        // Within Intermediate.
        (
            before: 1_150, after: 1_111, best: .intermediate,
            said: "Down a little today, still Intermediate"
        ),
        // Across into the next rank.
        (before: 1_080, after: 1_120, best: .intermediate, said: "Up today, into Intermediate"),
        // Back into Developing, one below the best reached: allowed.
        (before: 1_110, after: 1_080, best: .intermediate, said: "Down today, into Developing"),
        // Below Intermediate's band, kept at it, a rank under Advanced.
        (
            before: 1_120, after: 1_080, best: .advanced,
            said: "Down a little today, still Intermediate"
        ),
        (before: 1_000, after: 1_040, best: .advanced, said: "Up today, back toward Intermediate"),
        // Nothing above Expert.
        (before: 1_600, after: 1_620, best: .expert, said: "Up today, higher in Expert"),
    ])
    func todaysChangeIsSaidAgainstTheRanks(
        before: Double, after: Double, best: QuizRank, said: String
    ) {
        // Arrange
        let change = RatingChange(
            from: Self.standing(before, best: best), to: Self.standing(after, best: best))

        // Act
        let words = change.said

        // Assert
        #expect(words == said)
        #expect(change.direction == (after > before ? .up : .down))
    }

    @Test func lessThanAPointIsNoChange() {
        // Arrange
        let change = RatingChange(
            from: Self.standing(1_000, best: .developing),
            to: Self.standing(1_000.3, best: .developing))

        // Act & Assert
        #expect(change.direction == nil)
        #expect(change.said == nil)
    }

    @Test func aRankKeptAboveItsRatingsBandSaysWhy() {
        // Arrange: best Advanced, the rating now in Developing's band
        let kept = Self.standing(1_050, best: .advanced)
        let earned = Self.standing(1_150, best: .advanced)

        // Act & Assert: shown as Intermediate, and why
        #expect(kept.rank == .intermediate)
        #expect(
            kept.keptRankSaid
                == "Kept at Intermediate: a bad day can't drop you more than one rank below your best."
        )
        #expect(earned.keptRankSaid == nil)
    }

    @Test(arguments: [
        (
            domain: 700.0...1_200,
            marks: [
                RankMark(rank: .beginner, rating: 700), RankMark(rank: .developing, rating: 900),
                RankMark(rank: .intermediate, rating: 1_100),
            ]
        ),
        (
            domain: 600...1_000,
            marks: [
                RankMark(rank: .beginner, rating: 600), RankMark(rank: .developing, rating: 900),
            ]
        ),
    ])
    func everyRankWithABandOnTheChartIsNamedBeginnerAtTheFoot(
        domain: ClosedRange<Double>, marks: [RankMark]
    ) {
        // Act
        let named = QuizRating.rankMarks(in: domain)

        // Assert
        #expect(named == marks)
    }
}
