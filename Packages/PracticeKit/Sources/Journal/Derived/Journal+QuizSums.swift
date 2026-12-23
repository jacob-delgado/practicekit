import Foundation
import PracticeVocabulary
import SwiftData

/// A quiz day as the quiz sums it up: how many of its answers it reads,
/// and how many of them were right.
public struct QuizDayScore: Equatable, Sendable {
    /// The quiz's day.
    public let day: DayNumber
    /// Its answers of a topic and a rank the quiz names: right, wrong or
    /// left.
    public let named: Int
    /// Those of them that were right: its score.
    public let right: Int

    /// `day`'s quiz, `right` of its `named` answers right.
    public init(day: DayNumber, named: Int, right: Int) {
        self.day = day
        self.named = named
        self.right = right
    }
}

/// A person's quizzes as the Daily Quiz and Progress sum them up: the
/// days, their scores, and the standings at their ends.
public struct QuizSums: Equatable, Sendable {
    /// Every quiz day holding an answer the quiz names, oldest first.
    public let days: [QuizDayScore]
    /// Each topic's standing at the end of each of those days from the
    /// first day asked for on.
    public let standings: [DayNumber: [QuizTopic: QuizStanding]]
    /// Each topic's standing after every answer kept.
    public let now: [QuizTopic: QuizStanding]
}

/// A person's quizzes as Progress sums them up: the standings at the end
/// of each day from the first asked for on, now, and how many days.
public struct QuizRatings: Equatable, Sendable {
    /// Each topic's standing at the end of each quiz day holding an
    /// answer the quiz names, from the first day asked for on.
    public let standings: [DayNumber: [QuizTopic: QuizStanding]]
    /// Each topic's standing after every answer kept.
    public let now: [QuizTopic: QuizStanding]
    /// How many quiz days hold an answer the quiz names.
    public let dayCount: Int
}

extension Journal {
    /// `person`'s quiz ratings from `first` on, as ``quizSums(of:from:)``
    /// reads them, and how many days hold an answer the quiz names,
    /// counted, never read: Progress shows how many, not each one's
    /// score. Throws ``Failure/derivedFactsUpdating`` while what it reads
    /// is rebuilt.
    public func quizRatings(of person: Person, from first: DayNumber) throws -> QuizRatings {
        try checkDerivedFactsCurrent(of: person)
        let reading = readingContext()
        let personID = person.persistentModelID
        var standings = try Self.keptStandings(of: personID, from: first, in: reading)
        let refolded = try Self.quizDaysFromFirstUnderWay(of: personID, in: reading)
        let named = refolded.days.filter { $0.facts.namedAnswerCount > 0 }
        for (day, facts) in named where day >= first { standings[day] = facts.standings }
        let endedBefore = try Self.endedQuizDayCount(
            of: personID, before: refolded.days.first?.day, in: reading)
        return QuizRatings(
            standings: standings, now: refolded.end.standings,
            dayCount: endedBefore + named.count)
    }

    /// `person`'s quizzes summed up, with each topic's standing at the
    /// end of each quiz day from `first` on: what each ended day keeps,
    /// a row a day and a few for each day from `first`, never their
    /// answers. A day under way keeps nothing, so it and the days after
    /// it are folded from their answers, in the order taken, as the quiz
    /// rates them: only today's, but for a day left under way before a
    /// flight west. Read in a throwaway context and returned as values.
    /// Throws ``Failure/derivedFactsUpdating`` while what it reads is
    /// rebuilt.
    public func quizSums(of person: Person, from first: DayNumber) throws -> QuizSums {
        try checkDerivedFactsCurrent(of: person)
        let reading = readingContext()
        let personID = person.persistentModelID
        var scores = try Self.endedQuizScores(of: personID, in: reading)
        var standings = try Self.keptStandings(of: personID, from: first, in: reading)
        let refolded = try Self.quizDaysFromFirstUnderWay(of: personID, in: reading)
        for (day, facts) in refolded.days where facts.namedAnswerCount > 0 {
            scores[day] = QuizDayScore(
                day: day, named: facts.namedAnswerCount, right: facts.rightAnswerCount)
            if day >= first { standings[day] = facts.standings }
        }
        return QuizSums(
            days: scores.values.sorted { $0.day < $1.day }, standings: standings,
            now: refolded.end.standings)
    }

    /// Each topic's standing at the end of `person`'s last quiz day
    /// before `day`: as that day keeps it, or folded from the answers of
    /// a day under way and those after it, as ``quizSums(of:from:)``
    /// takes them.
    /// Throws ``Failure/derivedFactsUpdating`` while what it reads is
    /// rebuilt.
    public func quizStandings(
        of person: Person, endingBefore day: DayNumber
    ) throws -> [QuizTopic: QuizStanding] {
        try checkDerivedFactsCurrent(of: person)
        let reading = readingContext()
        let personID = person.persistentModelID
        let refolded = try Self.quizDaysFromFirstUnderWay(of: personID, in: reading)
        if let last = refolded.days.last(where: { $0.day < day }) {
            return last.facts.standings
        }
        return try Self.facts(endingDayBefore: day, of: personID, in: reading).standings
    }

    /// The scores the person `personID`'s ended quiz days keep, of those
    /// holding an answer the quiz names, by day: a row a day, three
    /// columns of it.
    private static func endedQuizScores(
        of personID: PersistentIdentifier, in context: ModelContext
    ) throws -> [DayNumber: QuizDayScore] {
        var descriptor = FetchDescriptor<QuizDay>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.endedAt != nil
                    && $0.namedAnswerCount > 0
            })
        descriptor.propertiesToFetch = [\.dayValue, \.namedAnswerCount, \.rightAnswerCount]
        return Dictionary(
            try context.fetch(descriptor).map {
                (
                    $0.day,
                    QuizDayScore(
                        day: $0.day, named: $0.namedAnswerCount, right: $0.rightAnswerCount)
                )
            },
            uniquingKeysWith: { first, _ in first })
    }

    /// How many of the person `personID`'s ended quiz days before `day`,
    /// or ever with none, hold an answer the quiz names: counted in the
    /// file, no day read.
    private static func endedQuizDayCount(
        of personID: PersistentIdentifier, before day: DayNumber?, in context: ModelContext
    ) throws -> Int {
        let end = day?.rawValue ?? .max
        return try context.fetchCount(
            FetchDescriptor<QuizDay>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID && $0.endedAt != nil
                        && $0.namedAnswerCount > 0 && $0.dayValue < end
                }))
    }

    /// The standings the person `personID`'s ended quiz days from `first`
    /// on keep, of those holding an answer the quiz names, by day.
    private static func keptStandings(
        of personID: PersistentIdentifier, from first: DayNumber, in context: ModelContext
    ) throws -> [DayNumber: [QuizTopic: QuizStanding]] {
        let start = first.rawValue
        let quizDays = try context.fetch(
            FetchDescriptor<QuizDay>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID && $0.dayValue >= start
                        && $0.endedAt != nil && $0.namedAnswerCount > 0
                }))
        let rows = try standingRows(of: quizDays, in: context)
        return Dictionary(
            quizDays.map { ($0.day, $0.facts(rows[$0.persistentModelID] ?? []).standings) },
            uniquingKeysWith: { first, _ in first })
    }

    /// The person `personID`'s quiz days from their first under way on,
    /// oldest first, each folded from its answers on the end of the day
    /// before, the first on the end of the ended day before it as kept;
    /// and the end of the last: the newest ended day's as kept, when none
    /// is under way.
    private static func quizDaysFromFirstUnderWay(
        of personID: PersistentIdentifier, in context: ModelContext
    ) throws -> (days: [(day: DayNumber, facts: QuizDayFacts)], end: QuizDayFacts) {
        var firstUnderWay = FetchDescriptor<QuizDay>(
            predicate: #Predicate { $0.person.persistentModelID == personID && $0.endedAt == nil },
            sortBy: [SortDescriptor(\.dayValue)])
        firstUnderWay.fetchLimit = 1
        guard let first = try context.fetch(firstUnderWay).first else {
            return (
                [], try facts(endingDayBefore: DayNumber(kept: .max), of: personID, in: context)
            )
        }
        let start = first.dayValue
        let quizDays = try context.fetch(
            FetchDescriptor<QuizDay>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID && $0.dayValue >= start
                },
                sortBy: [SortDescriptor(\.dayValue)]))
        let answers = try answers(of: quizDays, in: context)
        var facts = try facts(endingDayBefore: first.day, of: personID, in: context)
        let days = quizDays.map { quizDay in
            facts = QuizStandingsFold.fold(facts, answers: answers[quizDay.persistentModelID] ?? [])
            return (day: quizDay.day, facts: facts)
        }
        return (days, facts)
    }
}
