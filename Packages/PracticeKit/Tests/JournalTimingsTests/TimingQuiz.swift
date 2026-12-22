import Foundation
import Journal
import PracticeVocabulary
import Quiz

/// The Quiz screen (App/Sources/Quiz/QuizModel.swift) and the Journal
/// page's quiz days (App/Sources/Journal/JournalModel.swift), each over
/// every answer the person has given, as `QuizRecords.all` reads them.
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
        ]
    }

    /// The Quiz screen's open (`refresh()`'s `load`): every answer, the
    /// standings before today and now, and whether today's quiz was
    /// taken. Nearly all of it is the read of every answer, into the
    /// writing context, which its write after pays for too.
    func quizOpen() throws {
        let history = try quizRecords()
        let today = calendar.startOfDay(for: now)
        _ = QuizRating.standings(from: history.filter { $0.day < today })
        _ = QuizRating.standings(from: history)
        _ = try journal.quizDay(for: person, on: now, calendar: calendar)
    }

    /// The planner at today's quiz's start (`begin(for:in:at:)`): every
    /// answer, the learned cards, and the day's slots and first question
    /// planned over every answer. A floor for Start, not its cost: it
    /// leaves out `begin`'s two `QuizRating.standings` passes and the
    /// `startQuiz` write, and Start reads every answer again after the
    /// open did, so the open and Start together take about twice this
    /// row. About 94% of it is the read of every answer, the part
    /// per-question summaries replace; the planner's own work is about
    /// 20-25 ms.
    func quizPlanner() throws {
        let history = try quizRecords()
        let learned = Set(try journal.cardBoxes(for: person).filter { $0.value >= 2 }.keys)
        let today = calendar.startOfDay(for: now)
        let planner = QuizPlanner(
            history: history, learnedCards: learned, today: today,
            seed: QuizRandom.seed(day: today, person: person.id))
        _ = QuizRun.start(planner: planner, standings: [:], at: now, root: 0)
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
        try journal.quizAnswers(for: person, in: interval, calendar: calendar).compactMap {
            guard let topic = QuizTopic(rawValue: $0.topic), let rank = QuizRank(rawValue: $0.rank)
            else { return nil }
            return QuizAnswerRecord(
                day: $0.quizDay.day.start(in: calendar), order: $0.order,
                questionID: $0.questionID, topic: topic, rank: rank, outcome: $0.outcome,
                seconds: $0.seconds)
        }
    }
}
