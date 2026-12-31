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

    /// Each day's score in `days`, by the quiz's own rule for a day read
    /// twice (``QuizStreakCount/scores(_:)``).
    private static func rights(_ days: [QuizDayScore]) -> [DayNumber: Int] {
        QuizStreakCount.scores(days.map { ($0.day, $0.right) })
    }

    /// Each day's answers named in `days`; a day read twice says the same
    /// twice, or -1.
    private static func named(_ days: [QuizDayScore]) -> [DayNumber: Int] {
        Dictionary(days.map { ($0.day, $0.named) }, uniquingKeysWith: { $0 == $1 ? $0 : -1 })
    }

    @Test(arguments: 0..<UInt64(12))
    func theSumsAreWhatTheQuizWorksOutFromEveryAnswer(seed: UInt64) async throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.write(seed: seed, for: sam, in: journal)
        let records = try Self.records(sam, in: journal)
        let first = Self.day(3)

        // Act
        let sums = try journal.quizSums(of: sam, from: first)
        let earlier = try await journal.quizScores(of: sam, before: first)

        // Assert
        #expect(Self.rights(earlier + sums.days) == Self.rights(Self.scored(records)))
        #expect(Self.named(earlier + sums.days) == Self.named(Self.scored(records)))
        #expect(sums.dayCount == Self.scored(records).count)
        #expect(sums.standings == Self.rated(records, from: first))
        #expect(sums.now == QuizRating.standings(from: records))
    }

    /// The quiz's open reads its last 30 days at once, and the days
    /// before them, for the streak, a span of days a slice: a decade of
    /// daily quizzes read at once held the main actor past the bar.
    @Test func theDaysBeforeTheFirstAreReadASpanOfDaysASlice() async throws {
        // Arrange: ten days' quizzes, each ended
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for offset in 0..<10 {
            let quiz = try #require(
                try journal.startQuiz(
                    for: sam, at: Self.noon + Double(offset) * Self.dayLength,
                    calendar: Self.calendar))
            try journal.record(
                QuizDay.Answer(
                    order: 0, questionID: "q", topic: QuizTopic.allCases[0].rawValue, rank: 1,
                    outcome: .right, choice: "C", seconds: 5),
                in: quiz)
            try journal.endQuiz(quiz, early: false, at: quiz.startedAt + 600)
        }
        var slices = 0

        // Act
        let sums = try journal.quizSums(of: sam, from: Self.day(8))
        let earlier = try await journal.quizScores(
            of: sam, before: Self.day(8), daysASlice: 3, between: { slices += 1 })

        // Assert
        #expect(sums.days.map(\.day) == [Self.day(8), Self.day(9)])
        #expect(earlier.map(\.day) == (0..<8).map(Self.day))
        #expect(slices == 3)
    }

    /// What each slice reads: its span of days, as they are when it reads
    /// them, so a day ended meanwhile in a span still to come is read, and
    /// one in a span read already isn't, counted where the timings' wall
    /// clock moves with whatever else the Mac does.
    @Test func eachSliceReadsItsOwnSpanAsItIsThen() async throws {
        // Arrange: a quiz each day but the second and the fifth
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for offset in [0, 2, 3, 5, 6, 7] { try Self.quiz(on: offset, for: sam, in: journal) }
        var slices = 0

        // Act: three days a slice; after the first, the second and the
        // fifth days' quizzes are taken
        let earlier = try await journal.quizScores(
            of: sam, before: Self.day(8), daysASlice: 3,
            between: {
                slices += 1
                guard slices == 1 else { return }
                for offset in [1, 4] { try Self.quiz(on: offset, for: sam, in: journal) }
            })

        // Assert: the fifth day's, in the second slice, but not the
        // second's, in the first, read before it was taken
        #expect(earlier.map(\.day) == [0, 2, 3, 4, 5, 6, 7].map(Self.day))
        #expect(slices == 3)
    }

    /// Each slice fetches the rows of its own span of days alone, never
    /// the whole history filtered after: counted as rows fetched, which
    /// the outcome can't show, and the timings' wall clock shows only
    /// with whatever else the Mac does.
    @Test func eachSliceFetchesOnlyTheRowsOfItsSpan() async throws {
        // Arrange: a quiz each day but the second and the fifth
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for offset in [0, 2, 3, 5, 6, 7] { try Self.quiz(on: offset, for: sam, in: journal) }
        var fetched: [Int] = []

        // Act: three days a slice
        _ = try await journal.quizScores(
            of: sam, before: Self.day(8), daysASlice: 3, between: {},
            fetched: { fetched.append($0) })

        // Assert: the first and third days', the fourth and sixth's, then
        // the seventh and eighth's
        #expect(fetched == [2, 2, 2])
    }

    /// One right answer kept on the quiz `offset` days after the first,
    /// ended unless `underWay`.
    @discardableResult
    private static func quiz(
        on offset: Int, for person: Person, in journal: Journal, underWay: Bool = false
    ) throws -> QuizDay {
        let quiz = try #require(
            try journal.startQuiz(
                for: person, at: noon + Double(offset) * dayLength, calendar: calendar))
        try journal.record(
            QuizDay.Answer(
                order: 0, questionID: "q", topic: QuizTopic.allCases[0].rawValue, rank: 1,
                outcome: .right, choice: "C", seconds: 5),
            in: quiz)
        if !underWay { try journal.endQuiz(quiz, early: false, at: quiz.startedAt + 600) }
        return quiz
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
    /// read, a day under way among them, read two days a slice.
    @Test(arguments: 0..<UInt64(12))
    func theRatingsAreTheSumsStandingsAndCountTheirDays(seed: UInt64) async throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.write(seed: seed, for: sam, in: journal)
        let records = try Self.records(sam, in: journal)
        let first = Self.day(3)

        // Act
        let ratings = try await journal.quizRatings(of: sam, from: first, daysASlice: 2)

        // Assert
        #expect(ratings.dayCount == Self.scored(records).count)
        #expect(ratings.standings == Self.rated(records, from: first))
        #expect(ratings.now == QuizRating.standings(from: records))
    }

    /// Progress's All reads a decade of ended days' standings a span of
    /// days a slice, from the first on: each slice fetches its own span's
    /// days alone, counted as rows fetched, which the outcome can't show.
    @Test func eachRatingsSliceFetchesOnlyTheDaysOfItsSpan() async throws {
        // Arrange: a quiz each day but the second and the fifth
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for offset in [0, 2, 3, 5, 6, 7] { try Self.quiz(on: offset, for: sam, in: journal) }
        var fetched: [Int] = []

        // Act: every day's, three days a slice
        let ratings = try await journal.quizRatings(
            of: sam, from: Self.day(0), daysASlice: 3, between: {},
            fetched: { fetched.append($0) })

        // Assert: the first and third days', the fourth and sixth's, then
        // the seventh and eighth's
        #expect(fetched == [2, 2, 2])
        #expect(ratings.standings.keys.sorted() == [0, 2, 3, 5, 6, 7].map(Self.day))
    }

    /// A day under way as the read begins, ended before it is done, as
    /// another window's quiz ends: charted and counted once, as the read
    /// found it at its start, where the chart left it out and the count
    /// took it in.
    @Test func aDayEndedMidReadIsChartedAndCountedAsAtTheStart() async throws {
        // Arrange: quizzes ended on four days, and the fifth day's under way
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for offset in 0..<4 { try Self.quiz(on: offset, for: sam, in: journal) }
        let today = try Self.quiz(on: 4, for: sam, in: journal, underWay: true)
        let atTheStart = try await journal.quizRatings(of: sam, from: Self.day(0), daysASlice: 2)
        var slices = 0

        // Act: two days a slice; after the first, today's quiz ends
        let ratings = try await journal.quizRatings(
            of: sam, from: Self.day(0), daysASlice: 2,
            between: {
                slices += 1
                guard slices == 1 else { return }
                try journal.endQuiz(today, early: false, at: today.startedAt + 600)
            })

        // Assert
        #expect(ratings.standings.keys.sorted() == (0..<5).map(Self.day))
        #expect(ratings.standings == atTheStart.standings)
        #expect(ratings.dayCount == atTheStart.dayCount)
    }

    @Test func noQuizYetSumsToNothing() throws {
        // Arrange
        let journal = try Journal.inMemory()
        let sam = try journal.addPerson(named: "Sam", role: .student)

        // Act
        let sums = try journal.quizSums(of: sam, from: Self.day(0))

        // Assert
        #expect(sums.days.isEmpty)
        #expect(sums.dayCount == 0)
        #expect(sums.standings.isEmpty)
        #expect(sums.now == QuizRating.standings(from: []))
    }
}
