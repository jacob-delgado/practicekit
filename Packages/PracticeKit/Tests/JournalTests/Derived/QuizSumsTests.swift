import Foundation
import Journal
import PracticeVocabulary
import Quiz
import Testing

/// A person's quizzes summed up from what each ended day keeps, and a
/// day under way's answers, equal to what the quiz works out from every
/// answer (``QuizScoring/days(from:)``, ``QuizRating/standings(from:)``):
/// the days and their scores, the standings at each day's end and now,
/// and before a day, however the days end, a day under way before
/// others too, as one left before a flight west is.
@MainActor
struct QuizSumsTests {
    /// Noon, UTC, on the first quiz day of these tests.
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)
    private static let dayLength: TimeInterval = 86_400
    /// How many days the histories span.
    private static let dayCount = 8

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// The day `days` after the first.
    private static func day(_ days: Int) -> DayNumber {
        DayNumber(noon + Double(days) * dayLength, in: calendar)
    }

    /// The topics an answer is kept with: the quiz's five, and one no
    /// build names.
    private static let topics = QuizTopic.allCases.map(\.rawValue) + ["harmonica"]

    /// A seeded history for `person`: each day's quiz with random
    /// answers, of a rank the quiz may not name either, each day ended
    /// or left under way, in a random order.
    private static func write(
        seed: UInt64, for person: Person, in journal: Journal
    ) throws {
        var generator = SeededGenerator(seed: seed)
        for offset in (0..<dayCount).shuffled(using: &generator) {
            let quiz = try #require(
                try journal.startQuiz(
                    for: person, at: noon + Double(offset) * dayLength, calendar: calendar))
            for order in 0..<Int.random(in: 0...12, using: &generator) {
                let outcome = QuizOutcome.allCases.randomElement(using: &generator) ?? .right
                let topic = topics.randomElement(using: &generator) ?? ""
                try journal.record(
                    QuizDay.Answer(
                        order: order, questionID: "\(topic).\(order)", topic: topic,
                        rank: Int.random(in: 0...6, using: &generator), outcome: outcome,
                        choice: outcome == .unanswered ? "" : "C", seconds: 5),
                    in: quiz)
            }
            if Int.random(in: 0..<4, using: &generator) > 0 {
                try journal.endQuiz(quiz, early: false, at: quiz.startedAt + 600)
            }
        }
    }

    /// Every answer `person` gave, as the quiz reads them.
    private static func records(_ person: Person, in journal: Journal) throws -> [QuizAnswerRecord]
    {
        let interval = DateInterval(start: .distantPast, end: .distantFuture)
        let kept = try journal.quizAnswers(for: person, in: interval, calendar: calendar)
        return kept.compactMap { kept in
            let answer = kept.answer
            guard let topic = QuizTopic(rawValue: answer.topic),
                let rank = QuizRank(rawValue: answer.rank)
            else { return nil }
            return QuizAnswerRecord(
                day: kept.day.start(in: calendar), order: answer.order,
                questionID: answer.questionID, topic: topic, rank: rank, outcome: answer.outcome,
                seconds: answer.seconds)
        }
    }

    /// The quiz's days and scores from `records`.
    private static func scored(_ records: [QuizAnswerRecord]) -> [QuizDayScore] {
        QuizScoring.days(from: records).map { day in
            QuizDayScore(
                day: DayNumber(day.day, in: calendar), named: records.count { $0.day == day.day },
                right: day.score)
        }
    }

    /// Each topic's standing at the end of each day of `records` from
    /// `first` on, as the quiz rates them.
    private static func rated(
        _ records: [QuizAnswerRecord], from first: DayNumber
    ) -> [DayNumber: [QuizTopic: QuizStanding]] {
        Dictionary(
            uniqueKeysWithValues: Set(records.map(\.day)).compactMap { start in
                let day = DayNumber(start, in: calendar)
                guard day >= first else { return nil }
                return (day, QuizRating.standings(from: records.filter { $0.day <= start }))
            })
    }

    @Test(arguments: 0..<UInt64(12))
    func theSumsAreWhatTheQuizWorksOutFromEveryAnswer(seed: UInt64) throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.write(seed: seed, for: sam, in: journal)
        let records = try Self.records(sam, in: journal)
        let first = Self.day(3)

        // Act
        let sums = try journal.quizSums(of: sam, from: first)

        // Assert
        #expect(sums.days == Self.scored(records))
        #expect(sums.standings == Self.rated(records, from: first))
        #expect(sums.now == QuizRating.standings(from: records))
    }

    @Test(arguments: 0..<UInt64(12))
    func theStandingsBeforeADayAreTheQuizRatingOfTheAnswersBefore(seed: UInt64) throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.write(seed: seed, for: sam, in: journal)
        let records = try Self.records(sam, in: journal)
        let days = (0...Self.dayCount).map(Self.day)

        // Act
        let standings = try days.map { try journal.quizStandings(of: sam, endingBefore: $0) }

        // Assert
        #expect(
            standings
                == days.map { day in
                    QuizRating.standings(
                        from: records.filter { $0.day < day.start(in: Self.calendar) })
                })
    }

    /// Progress's read: the same standings, and the days counted, never
    /// read, a day under way among them.
    @Test(arguments: 0..<UInt64(12))
    func theRatingsAreTheSumsStandingsAndCountTheirDays(seed: UInt64) throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.write(seed: seed, for: sam, in: journal)
        let records = try Self.records(sam, in: journal)
        let first = Self.day(3)

        // Act
        let ratings = try journal.quizRatings(of: sam, from: first)

        // Assert
        #expect(ratings.dayCount == Self.scored(records).count)
        #expect(ratings.standings == Self.rated(records, from: first))
        #expect(ratings.now == QuizRating.standings(from: records))
    }

    @Test func noQuizYetSumsToNothing() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let sums = try journal.quizSums(of: sam, from: Self.day(0))

        // Assert
        #expect(sums.days.isEmpty)
        #expect(sums.standings.isEmpty)
        #expect(sums.now == QuizRating.standings(from: []))
    }
}
