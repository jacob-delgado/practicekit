import Foundation
import PracticeVocabulary
import Quiz
import Testing

/// Today's quiz under way: asked, answered, on to the next, and left.
struct QuizRunTests {
    private static let today = Date(timeIntervalSince1970: 1_796_000_000)
    private static let shown = today.addingTimeInterval(19 * 3_600)

    /// Today's run, its first question put at `shown`.
    private static func started() throws -> QuizRun {
        let planner = QuizPlanner(
            memory: QuizMemory(history: []), learnedCards: [], today: today, seed: 7)
        return try #require(QuizRun.start(planner: planner, standings: [:], at: shown, root: 2))
    }

    /// `run` with its question showing answered `right` or not, `seconds`
    /// after `shown`.
    private static func answering(
        _ run: inout QuizRun, right: Bool, after seconds: Double = 5
    ) throws {
        let item = run.current.item
        let choice = right ? item.answerIndex : (item.answerIndex + 1) % item.choices.count
        _ = try run.answer(choice, at: shown.addingTimeInterval(seconds))
    }

    @Test func aRunStartsOnItsFirstQuestion() throws {
        // Act
        let run = try Self.started()

        // Assert
        #expect(run.asked.count == 1)
        #expect(run.current.order == 0)
        #expect(run.current.root == 2)
        #expect(run.current.answer == .waiting)
        #expect(run.shownAt == Self.shown)
    }

    @Test(arguments: [true, false])
    func anAnswerIsKeptAndMovesItsTopicsRating(_ right: Bool) throws {
        // Arrange
        var run = try Self.started()
        let topic = run.current.item.question.topic

        // Act
        let item = run.current.item
        let choice = right ? item.answerIndex : (item.answerIndex + 1) % item.choices.count
        let answered = try run.answer(choice, at: Self.shown.addingTimeInterval(9))

        // Assert
        #expect(answered.answer == .answered(choice: choice, right: right, seconds: 9))
        #expect(run.current == answered)
        let moved = QuizStanding.start.answering(item.question.rank, right: right)
        #expect(run.standings[topic] == moved)
    }

    @Test func aQuestionIsAnsweredOnce() throws {
        // Arrange
        var run = try Self.started()
        try Self.answering(&run, right: true)

        // Act & Assert
        #expect(throws: QuizRun.Refusal.answered) {
            try run.answer(0, at: Self.shown.addingTimeInterval(8))
        }
    }

    @Test func aChoiceTheQuestionHasNotIsRefused() throws {
        // Arrange
        var run = try Self.started()
        let past = run.current.item.choices.count

        // Act & Assert
        #expect(throws: QuizRun.Refusal.noSuchChoice) {
            try run.answer(past, at: Self.shown.addingTimeInterval(8))
        }
        #expect(run.current.answer == .waiting)
    }

    @Test func nextWaitsForAnAnswer() throws {
        // Arrange
        var run = try Self.started()

        // Act & Assert
        #expect(throws: QuizRun.Refusal.notAnswered) {
            try run.next(at: Self.shown.addingTimeInterval(8), root: 0)
        }
        #expect(run.asked.count == 1)
    }

    @Test func tenAnswersEndTheRun() throws {
        // Arrange
        var run = try Self.started()
        var nexts: [QuizRun.Next] = []

        // Act
        for _ in 0..<QuizPlanner.length {
            try Self.answering(&run, right: true)
            nexts.append(try run.next(at: Self.shown.addingTimeInterval(6), root: 0))
        }

        // Assert
        #expect(nexts == Array(repeating: .asking, count: 9) + [.over])
        #expect(run.asked.map(\.order) == Array(0..<QuizPlanner.length))
        #expect(Set(run.asked.map(\.item.question.id)).count == QuizPlanner.length)
    }

    @Test func secondsCountFromTheLastPlaying() throws {
        // Arrange: played twice, the second 5 seconds in
        var run = try Self.started()
        run.played(at: Self.shown)
        run.played(at: Self.shown.addingTimeInterval(5))

        // Act
        try Self.answering(&run, right: true, after: 12)

        // Assert
        #expect(run.current.seconds == 7)
    }

    @Test func theNextQuestionCountsFromWhenItIsPut() throws {
        // Arrange: the first played 30 seconds in, answered at 40
        var run = try Self.started()
        run.played(at: Self.shown.addingTimeInterval(30))
        try Self.answering(&run, right: true, after: 40)

        // Act: the next put at 50 and answered at 56
        _ = try run.next(at: Self.shown.addingTimeInterval(50), root: 0)
        try Self.answering(&run, right: true, after: 56)

        // Assert
        #expect(run.shownAt == Self.shown.addingTimeInterval(50))
        #expect(run.current.seconds == 6)
    }

    @Test func leavingMidQuestionLeavesItAndTheRestUnanswered() throws {
        // Arrange: one answered, the second showing since 20 seconds in
        var run = try Self.started()
        try Self.answering(&run, right: true)
        _ = try run.next(at: Self.shown.addingTimeInterval(20), root: 0)

        // Act
        let left = run.leave(at: Self.shown.addingTimeInterval(35))

        // Assert
        #expect(left.map(\.order) == Array(1..<QuizPlanner.length))
        #expect(left.first?.answer == .left(seconds: 15))
        #expect(left.dropFirst().allSatisfy { $0.answer == .left(seconds: 0) })
        #expect(run.asked.count == QuizPlanner.length)
        #expect(run.asked[0].outcome == .right)
    }

    @Test func leavingWithAnAnswerShowingLeavesOnlyTheRest() throws {
        // Arrange
        var run = try Self.started()
        try Self.answering(&run, right: false)

        // Act
        let left = run.leave(at: Self.shown.addingTimeInterval(30))

        // Assert
        #expect(left.map(\.order) == Array(1..<QuizPlanner.length))
        #expect(run.asked[0].outcome == .wrong)
    }

    @Test func leavingAfterTheLastAnswerLeavesNothing() throws {
        // Arrange
        var run = try Self.started()
        for _ in 0..<QuizPlanner.length {
            try Self.answering(&run, right: true)
            _ = try run.next(at: Self.shown, root: 0)
        }

        // Act
        let left = run.leave(at: Self.shown.addingTimeInterval(300))

        // Assert
        #expect(left.isEmpty)
        #expect(run.asked.allSatisfy { $0.outcome == .right })
    }
}
