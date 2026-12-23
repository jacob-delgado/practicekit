import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// `person`'s ended quiz days on `days`, each with every topic's
    /// standing at its end and how many answers it holds, as saved. A few
    /// rows a day, through the (person, day) index and the days' ids,
    /// never the answers; read in a context of their own, so a long
    /// range's rows never stay in the writing context, where every save
    /// pays for each.
    /// Throws ``Failure/derivedFactsUpdating`` while they are rebuilt.
    public func quizStandings(
        of person: Person, days: ClosedRange<DayNumber>
    ) throws -> [DayNumber: QuizDayFacts] {
        try checkDerivedFactsCurrent(of: person)
        let personID = person.persistentModelID
        let (first, last) = (days.lowerBound.rawValue, days.upperBound.rawValue)
        let reading = readingContext()
        let quizDays = try reading.fetch(
            FetchDescriptor<QuizDay>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID && $0.dayValue >= first
                        && $0.dayValue <= last && $0.endedAt != nil
                }))
        let rows = try Self.standingRows(of: quizDays, in: reading)
        return Dictionary(
            quizDays.map { ($0.day, $0.facts(rows[$0.persistentModelID] ?? [])) },
            uniquingKeysWith: { first, _ in first })
    }

    /// Writes `person`'s standings afresh from `day` on, in the write
    /// under way: each ended quiz day from `day` to their newest, folded
    /// in turn on the end of the ended day before it, each topic's row
    /// updated in place, a missing one inserted and one of no topic
    /// deleted, one at a time; and the latest answer to each question
    /// those days hold, by the same rule. A late answer moves every day
    /// after its own, so it writes all of them. Nothing for someone being
    /// removed.
    func rederiveQuiz(_ person: Person, from day: DayNumber) throws {
        try rederiveQuiz(person, on: day.rawValue..<Int.max)
    }

    /// Writes `person`'s standings afresh on `days`, as
    /// ``rederiveQuiz(_:from:)`` does from a day on, folded on the end of
    /// the ended day before them as kept: a rebuild's slice, the days
    /// before folded already. Returns the questions whose latest answer
    /// it kept.
    @discardableResult
    func rederiveQuiz(_ person: Person, on days: Range<Int>) throws -> Set<String> {
        guard try !idsOfPeopleRemoved().contains(person.id) else { return [] }
        let walk = try Self.foldQuizDays(of: person.persistentModelID, on: days, in: context)
        for quizDay in walk.days { keep(quizDay.folded, of: quizDay.quizDay, in: quizDay.rows) }
        try keep(walk.latest, for: person)
        return Set(walk.latest.keys)
    }

    /// What the person `personID`'s quiz days from `day` on keep that
    /// their answers don't fold to, on the end of the ended day before:
    /// the first day whose standings differ, or else the latest answers
    /// of those days' questions; nil when they keep it all. Never writes.
    static func quizFactsNotKept(
        of personID: PersistentIdentifier, from day: DayNumber, in context: ModelContext
    ) throws -> QuizFactsNotKept? {
        let walk = try foldQuizDays(of: personID, on: day.rawValue..<Int.max, in: context)
        if let differing = walk.days.first(where: { !$0.keepsWhatItFolds }) {
            return .standings(on: differing.quizDay.day)
        }
        let questions = Array(walk.latest.keys)
        let first = day.rawValue
        let rows = try context.fetch(
            FetchDescriptor<QuizQuestionSummary>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID
                        && (questions.contains($0.questionID) || $0.dayValue >= first)
                }))
        let kept = Dictionary(grouping: rows, by: \.questionID).mapValues { $0.map(\.latest) }
        return kept == walk.latest.mapValues { [$0] } ? nil : .latestAnswers(from: day)
    }

    /// The person `personID`'s ended quiz days on `span`, oldest first,
    /// each with its standings and what its answers fold to on the end of
    /// the ended day before, as kept; and the latest answer to each
    /// question they hold.
    private static func foldQuizDays(
        of personID: PersistentIdentifier, on span: Range<Int>, in context: ModelContext
    ) throws -> FoldedQuizDays {
        var previous = try facts(
            endingDayBefore: DayNumber(kept: span.lowerBound), of: personID, in: context)
        let days = try context.fetch(endedQuizDays(of: personID, on: span))
        let answers = try answers(of: days, in: context)
        let rows = try standingRows(of: days, in: context)
        var walk = FoldedQuizDays()
        for quizDay in days {
            let dayAnswers = answers[quizDay.persistentModelID] ?? []
            let folded = QuizStandingsFold.fold(previous, answers: dayAnswers)
            walk.days.append(
                FoldedQuizDay(
                    quizDay: quizDay, rows: rows[quizDay.persistentModelID] ?? [], folded: folded))
            let latest = QuizStandingsFold.latest(of: dayAnswers, on: quizDay.day)
            walk.latest.merge(latest) { _, later in later }
            previous = folded
        }
        return walk
    }

    /// Keeps `facts` in `quizDay` and `rows`, its standings.
    private func keep(_ facts: QuizDayFacts, of quizDay: QuizDay, in rows: [QuizDayStanding]) {
        quizDay.apply(facts)
        var kept: Set<QuizTopic> = []
        for row in rows {
            if let topic = row.topic, let standing = facts.standings[topic],
                kept.insert(topic).inserted
            {
                row.apply(standing, misses: facts.misses[topic] ?? 0)
            } else {
                context.delete(row)
            }
        }
        for (topic, standing) in facts.standings where !kept.contains(topic) {
            context.insert(
                QuizDayStanding(
                    standing, misses: facts.misses[topic] ?? 0, of: topic, endingDay: quizDay))
        }
    }

    /// Keeps `latest`, each question's latest answer, in `person`'s rows,
    /// one a question: updated in place, a missing one inserted, a second
    /// deleted.
    private func keep(_ latest: [String: QuizLatestAnswer], for person: Person) throws {
        guard !latest.isEmpty else { return }
        let personID = person.persistentModelID
        let questions = Array(latest.keys)
        let rows = try context.fetch(
            FetchDescriptor<QuizQuestionSummary>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID && questions.contains($0.questionID)
                }))
        var kept: Set<String> = []
        for row in rows {
            if let answer = latest[row.questionID], kept.insert(row.questionID).inserted {
                row.apply(answer)
            } else {
                context.delete(row)
            }
        }
        for (question, answer) in latest where !kept.contains(question) {
            context.insert(QuizQuestionSummary(answer, to: question, for: person))
        }
    }

    /// Deletes `person`'s latest answers kept on `days` to questions
    /// other than `questions`, one at a time: in a rebuild, those the
    /// folds no longer give of those days' answers. A question answered
    /// later has its latest kept again by a later day's slice.
    func forgetLatestAnswers(
        of person: Person, on days: Range<Int>, butOf questions: Set<String>
    ) throws {
        let personID = person.persistentModelID
        let (first, end) = (days.lowerBound, days.upperBound)
        let rows = try context.fetch(
            FetchDescriptor<QuizQuestionSummary>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID && $0.dayValue >= first
                        && $0.dayValue < end
                }))
        for row in rows where !questions.contains(row.questionID) { context.delete(row) }
    }

    /// The end of the person `personID`'s newest ended quiz day before
    /// `day`, as kept: one day, through the (person, day) index; the
    /// fold's start before their first.
    static func facts(
        endingDayBefore day: DayNumber, of personID: PersistentIdentifier,
        in context: ModelContext
    ) throws -> QuizDayFacts {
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
        return seed.facts(rows[seed.persistentModelID] ?? [])
    }

    /// The fetch of the person `personID`'s ended quiz days on `span`,
    /// oldest first, through their (person, day) index.
    static func endedQuizDays(
        of personID: PersistentIdentifier, on span: Range<Int>
    ) -> FetchDescriptor<QuizDay> {
        let (first, end) = (span.lowerBound, span.upperBound)
        return FetchDescriptor(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.dayValue >= first
                    && $0.dayValue < end && $0.endedAt != nil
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

/// What a person's quiz days keep that their answers don't fold to.
enum QuizFactsNotKept: Equatable {
    /// A day's standings or answer count.
    case standings(on: DayNumber)
    /// The latest answer to a question answered from a day on, or a row
    /// that says one was.
    case latestAnswers(from: DayNumber)
}

/// An ended quiz day as the fold walks it: its standings as kept, and
/// what its answers fold to.
struct FoldedQuizDay {
    let quizDay: QuizDay
    let rows: [QuizDayStanding]
    let folded: QuizDayFacts

    /// Whether it keeps what its answers fold to, every row a topic of
    /// its own.
    @MainActor var keepsWhatItFolds: Bool {
        quizDay.facts(rows) == folded && rows.count == folded.standings.count
    }
}

/// Ended quiz days as the fold walks them, oldest first, and the latest
/// answer to each question they hold.
struct FoldedQuizDays {
    var days: [FoldedQuizDay] = []
    var latest: [String: QuizLatestAnswer] = [:]
}

extension QuizDay {
    /// What it keeps with `rows`, its standings, as the fold gives it: a
    /// row of no topic this build names left out.
    func facts(_ rows: [QuizDayStanding]) -> QuizDayFacts {
        let named = rows.compactMap { row in row.topic.map { ($0, row) } }
        return QuizDayFacts(
            standings: Dictionary(
                named.map { ($0, $1.standing) }, uniquingKeysWith: { first, _ in first }),
            misses: Dictionary(
                named.map { ($0, $1.misses) }, uniquingKeysWith: { first, _ in first }),
            answerCount: answerCount, namedAnswerCount: namedAnswerCount,
            rightAnswerCount: rightAnswerCount)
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
