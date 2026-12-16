import Foundation
import PracticeVocabulary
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

    /// Practice's rule (decided 2026-12-10): one day off a week keeps the
    /// run, and the streak counts the days taken.
    @Test func theStreakLetsOneDayOffAWeekPass() {
        // Arrange: Monday to Wednesday, Thursday off, then Friday and Saturday
        let days = [0, 1, 2, 4, 5].map { Self.day($0) }

        // Act
        let streak = QuizScoring.streak(
            days, today: Self.monday + 5 * 86_400, calendar: Self.calendar)

        // Assert
        #expect(streak.current == 5)
        #expect(streak.longest == 5)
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

    @Test func aSecondDayOffInAWeekEndsTheRun() {
        // Arrange: Monday and Tuesday, then Wednesday and Thursday off
        let days = [0, 1].map { Self.day($0) }

        // Act
        let streak = QuizScoring.streak(
            days, today: Self.monday + 4 * 86_400, calendar: Self.calendar)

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

    /// A quiz left early is a stopped day, not a low score: the questions
    /// left are kept as unanswered.
    @Test(arguments: [(1, true), (10, false)])
    func aDayLeftEarlyIsStopped(answered: Int, isStopped: Bool) {
        // Arrange
        let records = (0..<QuizPlanner.length).map { order in
            QuizAnswerRecord(
                day: Self.monday, order: order, questionID: "q\(order)", topic: .chords,
                rank: .beginner, outcome: order < answered ? .right : .unanswered, seconds: 5)
        }

        // Act
        let day = QuizScoring.days(from: records).first

        // Assert
        #expect(day?.answered == answered)
        #expect(day?.wasStopped == isStopped)
    }

    /// A chart needs two days for a line. Fewer days ever is "not enough
    /// yet"; months of quizzes with one in the range shown is the range's
    /// shortfall, not the person's.
    @Test(arguments: [
        (0, 0, QuizScoring.Shortfall.notEnoughYet), (1, 1, .notEnoughYet),
        (1, 40, .fewInRange(days: 1)), (0, 40, .fewInRange(days: 0)),
    ])
    func aChartTooShortForALineSaysWhy(
        daysShown: Int, daysEver: Int, shortfall: QuizScoring.Shortfall
    ) {
        // Act & Assert
        #expect(QuizScoring.shortfall(daysShown: daysShown, daysEver: daysEver) == shortfall)
    }

    @Test func twoDaysShownDrawALine() {
        // Act & Assert
        #expect(QuizScoring.shortfall(daysShown: 2, daysEver: 40) == nil)
    }

    /// Listening again is the habit an ear question wants, so its time
    /// counts from the last playing, not from when it was shown.
    @Test(arguments: [(TimeInterval?.none, 20.0), (TimeInterval?.some(15), 5.0)])
    func anAnswersTimeCountsFromTheLastPlaying(playedAgainAfter: TimeInterval?, seconds: Double) {
        // Arrange
        let shown = Self.monday
        let playedAgain = playedAgainAfter.map { shown + $0 }

        // Act
        let taken = QuizScoring.secondsToAnswer(
            shownAt: shown, lastPlayedAt: playedAgain, answeredAt: shown + 20)

        // Assert
        #expect(taken == seconds)
    }
}
