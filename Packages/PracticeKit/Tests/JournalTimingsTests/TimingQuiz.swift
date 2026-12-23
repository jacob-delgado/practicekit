import Foundation
import Journal
import PracticeVocabulary
import Quiz

/// The Quiz screen (App/Sources/Quiz/QuizModel.swift) and the Journal
/// page's quiz days (App/Sources/Journal/JournalModel.swift), as
/// `QuizRecords` reads them: the open over every answer, as values from a
/// throwaway context; the planner over a row a question and the newest
/// days' answers.
extension TimingScreens {
    /// The quiz's screens timed, in the table's order, for `scene`'s
    /// person.
    static func quizzes(_ scene: Scene) -> [Screen] {
        [
            Screen(name: "A Journal month's quiz days", scene: scene, rowsRead: nil) {
                try $0.one { try $0.journalMonthsQuizzes() }
            },
            Screen(name: "The quiz's open", scene: scene, rowsRead: nil) {
                try $0.one { try $0.quizOpen() }
            },
            Screen(name: "The quiz planner", scene: scene, rowsRead: nil) {
                try $0.one { try $0.quizPlanner() }
            },
            Screen(name: "A save after the quiz's open", scene: scene, rowsRead: nil) {
                try $0.quizOpen()
                return try $0.one { try $0.quizSave() }
            },
        ]
    }

    /// The Quiz screen's open (`refresh()`'s `load`): every answer, the
    /// standings before today and now, and whether today's quiz was
    /// taken. Nearly all of it is the read of every answer, as values
    /// from a throwaway context, so the writing context holds none.
    func quizOpen() throws {
        let history = try quizRecords()
        let today = calendar.startOfDay(for: now)
        _ = QuizRating.standings(from: history.filter { $0.day < today })
        _ = QuizRating.standings(from: history)
        _ = try journal.quizDay(for: person, on: now, calendar: calendar)
    }

    /// The planner at today's quiz's start (`begin(for:in:at:)`): what
    /// it remembers (`QuizRecords.memory`: a row a question, the newest
    /// ended day's misses and the newest days' answers), the learned
    /// cards, and the day's slots and first question. Start's open, which
    /// still reads every answer, is the row above; this leaves out
    /// `begin`'s two `QuizRating.standings` passes and the `startQuiz`
    /// write.
    func quizPlanner() throws {
        let recall = try journal.quizRecall(of: person)
        let memory = QuizMemory(
            seen: recall.latest.mapValues {
                QuizMemory.Seen(day: $0.day.start(in: calendar), outcome: $0.outcome)
            },
            misses: recall.misses, lastTen: recall.lastTen)
        let learned = Set(try journal.cardBoxes(for: person).filter { $0.value >= 2 }.keys)
        let today = calendar.startOfDay(for: now)
        let planner = QuizPlanner(
            memory: memory, learnedCards: learned, today: today,
            seed: QuizRandom.seed(day: today, person: person.id))
        _ = QuizRun.start(planner: planner, standings: [:], at: now, root: 0)
    }

    /// A save after the open, which pays for each row the open left in
    /// the writing context: a goal kept, as the harness's write after.
    func quizSave() throws {
        try journal.addGoal(.words("Timed"), source: .person, for: person, on: now)
    }

    /// The Journal page's quiz days in its month (`read(_:for:from:in:now:)`):
    /// the month's answers, summed by day.
    func journalMonthsQuizzes() throws {
        let month = calendar.dateInterval(of: .month, for: now) ?? DateInterval()
        _ = QuizScoring.days(from: try quizRecords(during: month)).filter { month.contains($0.day) }
    }

    /// The answers `person` gave on the days that begin in `interval`, in
    /// the order asked (App/Sources/Quiz/QuizRecords.swift,
    /// `answers(in:for:during:)`); every answer by default.
    private func quizRecords(
        during interval: DateInterval = DateInterval(start: .distantPast, end: .distantFuture)
    ) throws -> [QuizAnswerRecord] {
        try journal.quizAnswers(for: person, in: interval, calendar: calendar).compactMap { kept in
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
}
