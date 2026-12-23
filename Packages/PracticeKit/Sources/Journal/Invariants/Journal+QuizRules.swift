import Foundation
import PracticeVocabulary
import SwiftData

/// The rules of the quiz's derived rows: one standing a topic a day and
/// one latest answer a question, the faces their columns keep, and every
/// ended day's standings and count, and each question's latest answer,
/// what its person's answers fold to.
extension Journal {
    static var quizRules: [InvariantRule] {
        [
            .key(QuizDayStanding.self, "(quizDay, topicValue)") {
                [$0.quizDay.persistentModelID, $0.topicValue]
            },
            .key(QuizQuestionSummary.self, "(person, questionID)") {
                [$0.person.persistentModelID, $0.questionID]
            },
            .face("standing", of: QuizDayStanding.self, quizStandingBroken),
            .face("outcome", of: QuizQuestionSummary.self, quizLatestAnswerBroken),
            quizDaysMatchTheirAnswers("QuizDayStanding") { kept, folded in
                kept.facts.standings != folded.standings || kept.facts.misses != folded.misses
                    || kept.rows.count != folded.standings.count
            },
            quizDaysMatchTheirAnswers("QuizDay") { kept, folded in
                (kept.facts.answerCount, kept.facts.namedAnswerCount, kept.facts.rightAnswerCount)
                    != (folded.answerCount, folded.namedAnswerCount, folded.rightAnswerCount)
            },
            latestAnswersMatchTheirAnswers,
        ]
    }

    /// A topic's standing names a topic and a rank the quiz names, after
    /// no fewer than no answers and no misses.
    private static var quizStandingBroken: [Predicate<QuizDayStanding>] {
        let topics = QuizTopic.allCases.map(\.rawValue)
        let (lowest, highest) = (QuizRank.beginner.rawValue, QuizRank.expert.rawValue)
        return [
            #Predicate { !topics.contains($0.topicValue) },
            #Predicate { $0.best < lowest || $0.best > highest },
            #Predicate { $0.answered < 0 },
            #Predicate { $0.misses < 0 },
        ]
    }

    /// A question's latest answer went as the quiz names an outcome.
    private static var quizLatestAnswerBroken: [Predicate<QuizQuestionSummary>] {
        let outcomes = QuizOutcome.allCases.map(\.rawValue)
        return [#Predicate { !outcomes.contains($0.outcomeValue) }]
    }

    /// Each person's latest answer to each question they answered on an
    /// ended quiz day is the last of them in the order asked, one row a
    /// question, and no row names a question they never answered so: the
    /// rows that break it, and each such question with no row. Walks
    /// every person's answers, but for someone being removed.
    private static var latestAnswersMatchTheirAnswers: InvariantRule {
        InvariantRule(name: "derived QuizQuestionSummary", walksRows: true) { context in
            let removed = try context.fetch(FetchDescriptor<RemovedPerson>()).map(\.id)
            let people = try context.fetch(
                FetchDescriptor<Person>(predicate: #Predicate { !removed.contains($0.id) }))
            return try people.reduce(0) { count, person in
                let personID = person.persistentModelID
                let folded = try latestAnswersFolded(of: personID, in: context)
                let rows = try context.fetch(
                    FetchDescriptor<QuizQuestionSummary>(
                        predicate: #Predicate { $0.person.persistentModelID == personID }))
                let named = Set(rows.map(\.questionID))
                return count + rows.count { folded[$0.questionID] != $0.latest }
                    + folded.keys.count { !named.contains($0) }
            }
        }
    }

    /// The latest answer to each question the person `personID` answered
    /// on an ended quiz day, folded from their first.
    private static func latestAnswersFolded(
        of personID: PersistentIdentifier, in context: ModelContext
    ) throws -> [String: QuizLatestAnswer] {
        let quizDays = try context.fetch(
            endedQuizDays(of: personID, on: Int.min..<Int.max))
        let answers = try answers(of: quizDays, in: context)
        return quizDays.reduce(into: [:]) { latest, quizDay in
            latest.merge(
                QuizStandingsFold.latest(
                    of: answers[quizDay.persistentModelID] ?? [], on: quizDay.day)
            ) { _, later in later }
        }
    }

    /// What a day under way keeps: no standings and no answers.
    private static let nothingYet = QuizDayFacts(
        standings: [:], misses: [:], answerCount: 0, namedAnswerCount: 0, rightAnswerCount: 0)

    /// What a quiz day keeps: its standings' rows, and the facts they
    /// and its answer counts make.
    private typealias KeptQuizDay = (rows: [QuizDayStanding], facts: QuizDayFacts)

    /// Each person's quiz days keep what their answers fold to from their
    /// first, a day under way nothing yet: the days whose `model` rows
    /// `differ` finds don't. Walks every person's answers, but for
    /// someone being removed.
    private static func quizDaysMatchTheirAnswers(
        _ model: String, differ: @escaping @MainActor (KeptQuizDay, QuizDayFacts) -> Bool
    ) -> InvariantRule {
        InvariantRule(name: "derived \(model)", walksRows: true) { context in
            let removed = try context.fetch(FetchDescriptor<RemovedPerson>()).map(\.id)
            let people = try context.fetch(
                FetchDescriptor<Person>(predicate: #Predicate { !removed.contains($0.id) }))
            return try people.reduce(0) { count, person in
                let days = try quizDaysFolded(of: person.persistentModelID, in: context)
                return count + days.count { differ($0.kept, $0.folded) }
            }
        }
    }

    /// Each of the person `personID`'s quiz days, oldest first, with what
    /// it keeps and what its answers fold to from their first: no
    /// standings and no answers while under way, as it keeps none yet.
    private static func quizDaysFolded(
        of personID: PersistentIdentifier, in context: ModelContext
    ) throws -> [(kept: KeptQuizDay, folded: QuizDayFacts)] {
        let quizDays = try context.fetch(
            FetchDescriptor<QuizDay>(
                predicate: #Predicate { $0.person.persistentModelID == personID },
                sortBy: [SortDescriptor(\.dayValue)]))
        let answers = try answers(of: quizDays, in: context)
        let rows = try standingRows(of: quizDays, in: context)
        var previous = QuizStandingsFold.start
        return quizDays.map { quizDay in
            let id = quizDay.persistentModelID
            let kept = (rows: rows[id] ?? [], facts: quizDay.facts(rows[id] ?? []))
            guard quizDay.endedAt != nil else {
                return (kept, Self.nothingYet)
            }
            let folded = QuizStandingsFold.fold(previous, answers: answers[id] ?? [])
            previous = folded
            return (kept, folded)
        }
    }
}
