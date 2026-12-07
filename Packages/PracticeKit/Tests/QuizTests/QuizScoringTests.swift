import Foundation
import Quiz
import Testing

struct QuizScoringTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }

    private static let monday = Date(timeIntervalSince1970: 1_795_996_800)

    private static func day(_ offset: Int, score: Int = 7) -> QuizScoring.Day {
        QuizScoring.Day(
            day: monday + Double(offset) * 86_400, score: score, points: 0, seconds: 120)
    }

    @Test(arguments: [
        (QuizRank.beginner, QuizOutcome.right, 30.0, 10), (.beginner, .right, 8, 15),
        (.beginner, .right, 15, 13), (.expert, .right, 5, 75), (.expert, .right, 60, 50),
        (.expert, .wrong, 5, 0), (.advanced, .unanswered, 0, 0),
    ])
    func pointsRewardRightAnswersAndSpeedButNeverTakeAway(
        rank: QuizRank, outcome: QuizOutcome, seconds: Double, points: Int
    ) {
        // Act & Assert
        #expect(QuizScoring.points(rank: rank, outcome: outcome, seconds: seconds) == points)
    }

    @Test func theStreakCountsDaysInARow() {
        // Arrange: Monday to Wednesday, then Friday and Saturday
        let days = [0, 1, 2, 4, 5].map { Self.day($0) }

        // Act
        let streak = QuizScoring.streak(
            days, today: Self.monday + 5 * 86_400, calendar: Self.calendar)

        // Assert
        #expect(streak.current == 2)
        #expect(streak.longest == 3)
    }

    @Test func todaysQuizNotYetTakenKeepsYesterdaysRun() {
        // Arrange
        let days = [0, 1].map { Self.day($0) }

        // Act
        let streak = QuizScoring.streak(
            days, today: Self.monday + 2 * 86_400, calendar: Self.calendar)

        // Assert
        #expect(streak.current == 2)
    }

    @Test func aMissedDayEndsTheRun() {
        // Arrange
        let days = [0, 1].map { Self.day($0) }

        // Act
        let streak = QuizScoring.streak(
            days, today: Self.monday + 3 * 86_400, calendar: Self.calendar)

        // Assert
        #expect(streak.current == 0)
        #expect(streak.longest == 2)
    }

    @Test func perfectTensAreCounted() {
        // Arrange
        let days = [Self.day(0, score: 10), Self.day(1, score: 9), Self.day(2, score: 10)]

        // Act
        let streak = QuizScoring.streak(
            days, today: Self.monday + 2 * 86_400, calendar: Self.calendar)

        // Assert
        #expect(streak.perfect == 2)
    }

    @Test func aDayIsScoredOutOfTenWithUnansweredWrong() {
        // Arrange
        let outcomes: [QuizOutcome] = [.right, .right, .wrong, .unanswered]
        let records = outcomes.indices.map { order in
            QuizAnswerRecord(
                day: Self.monday, order: order, questionID: "q\(order)", topic: .chords,
                rank: .developing, outcome: outcomes[order], seconds: 12)
        }

        // Act
        let days = QuizScoring.days(from: records)

        // Assert: two right at Developing within 20 s, 25 points each
        #expect(days.first?.score == 2)
        #expect(days.first?.points == 50)
    }
}
