import Foundation
import PracticeVocabulary
import SwiftData

/// What the quiz planner needs of a person's answers, as the journal keeps
/// it: each question's latest answer, each topic's misses ever and its
/// last ten outcomes, oldest first.
public struct QuizRecall: Equatable, Sendable {
    /// Each question's latest answer, by its id.
    public let latest: [String: QuizLatestAnswer]
    /// Each topic's answers that weren't right, ever: wrong or left.
    public let misses: [QuizTopic: Int]
    /// Each topic's last ten answers' outcomes, oldest first.
    public let lastTen: [QuizTopic: [QuizOutcome]]
}

extension Journal {
    /// The quiz days a page of the last ten's walk reads, newest first.
    private static let quizRecallPage = 10

    /// What `person`'s answers leave the quiz planner, read in a
    /// throwaway context and returned as values, so no row of theirs stays
    /// in the writing context, which every save pays for: the kept latest
    /// answers and the newest ended day's misses, with the answers of a
    /// day under way on top; and each topic's last ten, from the newest
    /// days' answers, a page of days at a time until each topic has ten,
    /// or all it ever had.
    /// Throws ``Failure/derivedFactsUpdating`` while what it reads is
    /// rebuilt.
    public func quizRecall(of person: Person) throws -> QuizRecall {
        try checkDerivedFactsCurrent(of: person)
        let reading = readingContext()
        let personID = person.persistentModelID
        let underWay = try reading.fetch(
            FetchDescriptor<QuizDay>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID && $0.endedAt == nil
                },
                sortBy: [SortDescriptor(\.dayValue)]))
        let running = try Self.answers(of: underWay, in: reading)
        var latest = try Self.keptLatestAnswers(of: personID, in: reading)
        var facts = try Self.facts(
            endingDayBefore: DayNumber(kept: .max), of: personID, in: reading)
        for quizDay in underWay {
            let answers = running[quizDay.persistentModelID] ?? []
            facts = QuizStandingsFold.fold(facts, answers: answers)
            for (question, answer) in QuizStandingsFold.latest(of: answers, on: quizDay.day)
            where Self.comesAfter(answer, latest[question]) {
                latest[question] = answer
            }
        }
        return QuizRecall(
            latest: latest, misses: facts.misses,
            lastTen: try Self.lastTenOutcomes(of: personID, totals: facts, in: reading))
    }

    /// Whether `answer` was asked after `kept`, by day, then order; after
    /// none.
    private static func comesAfter(_ answer: QuizLatestAnswer, _ kept: QuizLatestAnswer?) -> Bool {
        guard let kept else { return true }
        return (answer.day, answer.order) > (kept.day, kept.order)
    }

    /// The person `personID`'s kept latest answers, by question.
    private static func keptLatestAnswers(
        of personID: PersistentIdentifier, in context: ModelContext
    ) throws -> [String: QuizLatestAnswer] {
        let rows = try context.fetch(
            FetchDescriptor<QuizQuestionSummary>(
                predicate: #Predicate { $0.person.persistentModelID == personID }))
        return Dictionary(
            rows.map { ($0.questionID, $0.latest) }, uniquingKeysWith: { first, _ in first })
    }

    /// Each topic's last ten outcomes, oldest first: the person
    /// `personID`'s quiz days newest first, a page at a time, their
    /// answers by the days' ids, until every topic has ten or every
    /// answer it ever had, as `totals` counts them: answered, and missed.
    /// A topic with fewer than ten ever, as one new to the quiz has,
    /// would otherwise read every day.
    private static func lastTenOutcomes(
        of personID: PersistentIdentifier, totals: QuizDayFacts, in context: ModelContext
    ) throws -> [QuizTopic: [QuizOutcome]] {
        var outcomes = Dictionary(
            uniqueKeysWithValues: QuizTopic.allCases.map { ($0, TopicOutcomes()) })
        var page = FetchDescriptor<QuizDay>(
            predicate: #Predicate { $0.person.persistentModelID == personID },
            sortBy: [SortDescriptor(\.dayValue, order: .reverse)])
        page.fetchLimit = quizRecallPage
        page.fetchOffset = 0
        while outcomes.contains(where: { !$0.value.isWhole(in: totals, of: $0.key) }) {
            let days = try context.fetch(page)
            let answers = try Self.answers(of: days, in: context)
            for quizDay in days {
                let asked = QuizStandingsFold.asked(answers[quizDay.persistentModelID] ?? [])
                for answer in asked.reversed() {
                    guard let topic = answer.topic, answer.rank != nil else { continue }
                    outcomes[topic, default: TopicOutcomes()].count(answer.outcome)
                }
            }
            guard days.count == quizRecallPage else { break }
            page.fetchOffset = (page.fetchOffset ?? 0) + quizRecallPage
        }
        return outcomes.mapValues { Array($0.newestFirst.prefix(TopicOutcomes.recent).reversed()) }
    }
}

/// A topic's outcomes as the walk back through the quiz days finds them,
/// newest first, and how many were answered and missed.
private struct TopicOutcomes {
    /// How many of a topic's latest answers ``QuizRecall/lastTen`` holds.
    static let recent = 10

    private(set) var newestFirst: [QuizOutcome] = []
    private var answered = 0
    private var missed = 0

    /// Counts the next answer back, which went as `outcome`.
    mutating func count(_ outcome: QuizOutcome) {
        newestFirst.append(outcome)
        if outcome != .unanswered { answered += 1 }
        if outcome != .right { missed += 1 }
    }

    /// Whether it holds the last ten, or every answer `topic` has had, as
    /// `totals` counts them.
    func isWhole(in totals: QuizDayFacts, of topic: QuizTopic) -> Bool {
        newestFirst.count >= Self.recent
            || (answered >= totals.standings[topic, default: .start].answered
                && missed >= totals.misses[topic, default: 0])
    }
}
