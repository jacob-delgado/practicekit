import Foundation
import PracticeVocabulary
import SwiftData

/// The rules of the quiz's derived rows: one standing a topic a day, the
/// face its columns keep, and every ended day's standings and count what
/// its person's answers fold to.
extension Journal {
    static var quizRules: [InvariantRule] {
        [
            .key(QuizDayStanding.self, "(quizDay, topicValue)") {
                [$0.quizDay.persistentModelID, $0.topicValue]
            },
            .face("standing", of: QuizDayStanding.self, quizStandingBroken),
            quizDaysMatchTheirAnswers("QuizDayStanding") { kept, folded in
                kept.facts.standings != folded.standings
                    || kept.rows.count != folded.standings.count
            },
            quizDaysMatchTheirAnswers("QuizDay") { kept, folded in
                kept.facts.answerCount != folded.answerCount
            },
        ]
    }

    /// A topic's standing names a topic and a rank the quiz names, after
    /// no fewer than no answers.
    private static var quizStandingBroken: [Predicate<QuizDayStanding>] {
        let topics = QuizTopic.allCases.map(\.rawValue)
        let (lowest, highest) = (QuizRank.beginner.rawValue, QuizRank.expert.rawValue)
        return [
            #Predicate { !topics.contains($0.topicValue) },
            #Predicate { $0.best < lowest || $0.best > highest },
            #Predicate { $0.answered < 0 },
        ]
    }

    /// What a quiz day keeps: its standings' rows, and the facts they
    /// and its answer count make.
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
        var standings = QuizStandingsFold.start
        return quizDays.map { quizDay in
            let id = quizDay.persistentModelID
            let kept = (rows: rows[id] ?? [], facts: quizDay.facts(rows[id] ?? []))
            guard quizDay.endedAt != nil else {
                return (kept, QuizDayFacts(standings: [:], answerCount: 0))
            }
            let folded = QuizStandingsFold.fold(standings, answers: answers[id] ?? [])
            standings = folded.standings
            return (kept, folded)
        }
    }
}
