import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// `person`'s ended quiz days on `days`, each with every topic's
    /// standing at its end and how many answers it holds, as kept. A few
    /// rows, through the (person, day) index and the days' ids, never the
    /// answers.
    public func quizStandings(
        of person: Person, days: ClosedRange<DayNumber>
    ) throws -> [DayNumber: QuizDayFacts] {
        let personID = person.persistentModelID
        let (first, last) = (days.lowerBound.rawValue, days.upperBound.rawValue)
        let quizDays = try context.fetch(
            FetchDescriptor<QuizDay>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID && $0.dayValue >= first
                        && $0.dayValue <= last && $0.endedAt != nil
                }))
        let rows = try Self.standingRows(of: quizDays, in: context)
        return Dictionary(
            quizDays.map { ($0.day, $0.facts(rows[$0.persistentModelID] ?? [])) },
            uniquingKeysWith: { first, _ in first })
    }

    /// Writes `person`'s standings afresh from `day` on, in the write
    /// under way: each ended quiz day from `day` to their newest, folded
    /// in turn on the standings at the end of the ended day before it,
    /// each topic's row updated in place, a missing one inserted and one
    /// of no topic deleted, one at a time. A late answer moves every day
    /// after its own, so it writes all of them. Nothing for someone being
    /// removed.
    func rederiveQuiz(_ person: Person, from day: DayNumber) throws {
        guard try !idsOfPeopleRemoved().contains(person.id) else { return }
        let personID = person.persistentModelID
        var standings = try Self.standings(endingDayBefore: day, of: personID, in: context)
        let days = try context.fetch(Self.endedQuizDays(of: personID, from: day))
        let answers = try Self.answers(of: days, in: context)
        let rows = try Self.standingRows(of: days, in: context)
        for quizDay in days {
            let facts = QuizStandingsFold.fold(
                standings, answers: answers[quizDay.persistentModelID] ?? [])
            keep(facts, of: quizDay, in: rows[quizDay.persistentModelID] ?? [])
            standings = facts.standings
        }
    }

    /// The first of the person `personID`'s ended quiz days from `day` on
    /// that doesn't keep what its answers fold to, on the standings kept
    /// at the end of the ended day before (every row a topic of its own);
    /// nil when every one does. Never writes.
    static func firstQuizDayNotKept(
        of personID: PersistentIdentifier, from day: DayNumber, in context: ModelContext
    ) throws -> DayNumber? {
        var standings = try standings(endingDayBefore: day, of: personID, in: context)
        let days = try context.fetch(endedQuizDays(of: personID, from: day))
        let answers = try answers(of: days, in: context)
        let rows = try standingRows(of: days, in: context)
        for quizDay in days {
            let id = quizDay.persistentModelID
            let folded = QuizStandingsFold.fold(standings, answers: answers[id] ?? [])
            let kept = rows[id] ?? []
            guard quizDay.facts(kept) == folded, kept.count == folded.standings.count else {
                return quizDay.day
            }
            standings = folded.standings
        }
        return nil
    }

    /// Keeps `facts` in `quizDay` and `rows`, its standings.
    private func keep(_ facts: QuizDayFacts, of quizDay: QuizDay, in rows: [QuizDayStanding]) {
        quizDay.apply(answerCount: facts.answerCount)
        var kept: Set<QuizTopic> = []
        for row in rows {
            if let topic = row.topic, let standing = facts.standings[topic],
                kept.insert(topic).inserted
            {
                row.apply(standing)
            } else {
                context.delete(row)
            }
        }
        for (topic, standing) in facts.standings where !kept.contains(topic) {
            context.insert(QuizDayStanding(standing, of: topic, endingDay: quizDay))
        }
    }

    /// The standings at the end of the person `personID`'s newest ended
    /// quiz day before `day`, as kept: one day, through the (person, day)
    /// index; every topic's start before their first.
    static func standings(
        endingDayBefore day: DayNumber, of personID: PersistentIdentifier,
        in context: ModelContext
    ) throws -> [QuizTopic: QuizStanding] {
        let before = day.rawValue
        var newest = FetchDescriptor<QuizDay>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.dayValue < before
                    && $0.endedAt != nil
            },
            sortBy: [SortDescriptor(\.dayValue, order: .reverse)])
        newest.fetchLimit = 1
        guard let seed = try context.fetch(newest).first else { return QuizStandingsFold.start }
        let rows = try standingRows(of: [seed], in: context)
        return seed.facts(rows[seed.persistentModelID] ?? []).standings
    }

    /// The fetch of the person `personID`'s ended quiz days from `day`
    /// on, oldest first, through their (person, day) index.
    static func endedQuizDays(
        of personID: PersistentIdentifier, from day: DayNumber
    ) -> FetchDescriptor<QuizDay> {
        let first = day.rawValue
        return FetchDescriptor(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.dayValue >= first
                    && $0.endedAt != nil
            },
            sortBy: [SortDescriptor(\.dayValue)])
    }

    /// The answers of `days`, as the fold reads them, by day, in their
    /// order: one fetch by the days' ids.
    static func answers(
        of days: [QuizDay], in context: ModelContext
    ) throws -> [PersistentIdentifier: [AnswerFacts]] {
        let ids = days.map(\.persistentModelID)
        let answers = try context.fetch(
            FetchDescriptor<QuizAnswer>(
                predicate: #Predicate { ids.contains($0.quizDay.persistentModelID) },
                sortBy: [SortDescriptor(\.order)]))
        return Dictionary(grouping: answers) { $0.quizDay.persistentModelID }
            .mapValues { $0.map(AnswerFacts.init) }
    }

    /// The standings kept of `days`, by day: one fetch by the days' ids.
    static func standingRows(
        of days: [QuizDay], in context: ModelContext
    ) throws -> [PersistentIdentifier: [QuizDayStanding]] {
        let ids = days.map(\.persistentModelID)
        let rows = try context.fetch(
            FetchDescriptor<QuizDayStanding>(
                predicate: #Predicate { ids.contains($0.quizDay.persistentModelID) }))
        return Dictionary(grouping: rows) { $0.quizDay.persistentModelID }
    }
}

extension QuizDay {
    /// What it keeps with `rows`, its standings, as the fold gives it: a
    /// row of no topic this build names left out.
    func facts(_ rows: [QuizDayStanding]) -> QuizDayFacts {
        QuizDayFacts(
            standings: Dictionary(
                rows.compactMap { row in row.topic.map { ($0, row.standing) } },
                uniquingKeysWith: { first, _ in first }),
            answerCount: answerCount)
    }
}

extension AnswerFacts {
    /// `answer`'s stored values.
    init(_ answer: QuizAnswer) {
        self.init(
            order: answer.order, questionID: answer.questionID, topic: answer.topic,
            rank: answer.rank, outcome: answer.outcomeValue)
    }
}
