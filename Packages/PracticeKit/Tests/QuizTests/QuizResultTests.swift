import Foundation
import PracticeVocabulary
import Quiz
import Testing

/// A day's quiz as it ended: its score, what went unanswered, its points.
struct QuizResultTests {
    /// A question of `rank` ending as `outcome` after `seconds`.
    private static func asked(
        _ order: Int, _ outcome: QuizOutcome, rank: QuizRank = .beginner, seconds: Double = 5
    ) throws -> QuizRun.Asked {
        let question = try #require(QuizBank.all.first { $0.rank == rank })
        let item = QuizItem(
            question: question, choices: [question.answer], answerIndex: 0, isReview: false)
        let answer: QuizRun.Asked.Answer =
            switch outcome {
            case .right: .answered(choice: 0, right: true, seconds: seconds)
            case .wrong: .answered(choice: nil, right: false, seconds: seconds)
            case .unanswered: .left(seconds: seconds)
            }
        return QuizRun.Asked(order: order, item: item, root: 0, answer: answer)
    }

    @Test func aQuizLeftEarlyCountsItsUnansweredAsMissed() throws {
        // Arrange: seven answered, three left
        let outcomes: [QuizOutcome] = [.right, .right, .wrong, .right, .wrong, .right, .right]
        let answered = try outcomes.enumerated().map { try Self.asked($0.offset, $0.element) }
        let left = try (7..<10).map { try Self.asked($0, .unanswered, seconds: 0) }

        // Act
        let result = QuizResult(asked: answered + left)

        // Assert
        #expect(result.score == 5)
        #expect(result.unanswered == 3)
        #expect(result.seconds == 35)
    }

    @Test func aQuizCutShortCountsTheQuestionsNeverPutAsMissed() throws {
        // Arrange: the app quit after four answers, before any was left,
        // so the rest were never kept
        let outcomes: [QuizOutcome] = [.right, .wrong, .right, .right]
        let answered = try outcomes.enumerated().map { try Self.asked($0.offset, $0.element) }

        // Act
        let result = QuizResult(asked: answered)

        // Assert: stopped after four, not four of four
        #expect(result.score == 3)
        #expect(result.unanswered == 6)
    }

    @Test func pointsCountRightAnswersWithTheirBonus() throws {
        // Arrange: an intermediate one right in 8 seconds, one wrong
        let right = try Self.asked(0, .right, rank: .intermediate, seconds: 8)
        let wrong = try Self.asked(1, .wrong, rank: .intermediate, seconds: 8)

        // Act
        let result = QuizResult(asked: [right, wrong])

        // Assert
        #expect(
            result.points
                == QuizScoring.points(rank: .intermediate, outcome: .right, seconds: 8))
    }
}
