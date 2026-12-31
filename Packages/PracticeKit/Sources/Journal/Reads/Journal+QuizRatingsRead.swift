import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// `person`'s quiz ratings from `first` on, as ``quizSums(of:from:)``
    /// reads them, and how many days hold an answer the quiz names,
    /// counted, never read: Progress shows how many, not each one's
    /// score. The days from the first under way on are folded from their
    /// answers, and the ended days before it counted, as the read begins,
    /// so a day that ends while it goes on is charted and counted as it
    /// was then. As a long read, the standings each ended day keeps a
    /// span of days a slice, alone in a context that never saves, with
    /// `between` after each slice: over All, a decade of daily quizzes'
    /// standings read at once held the main actor past the bar. A slice
    /// spans `daysASlice` days, or about ``SliceSize/aim`` of them.
    /// Throws ``Failure/derivedFactsUpdating`` while what it reads is
    /// rebuilt, and `CancellationError` once its task is cancelled or
    /// `person`'s removal begins.
    public func quizRatings(
        of person: Person, from first: DayNumber, daysASlice: Int? = nil,
        between: () async throws -> Void = { await Task.yield() }
    ) async throws -> QuizRatings {
        try await quizRatings(
            of: person, from: first, daysASlice: daysASlice, between: between,
            fetched: { _ in })
    }

    /// ``quizRatings(of:from:daysASlice:between:)``, telling `fetched`
    /// how many days each slice fetched, for a test to count: the days
    /// of its span alone, never the whole history filtered after.
    package func quizRatings(
        of person: Person, from first: DayNumber, daysASlice: Int? = nil,
        between: () async throws -> Void, fetched: @escaping (Int) -> Void
    ) async throws -> QuizRatings {
        try checkDerivedFactsCurrent(of: person)
        return try await readAtLength(of: person) { read in
            let reading = readingContext()
            let personID = person.persistentModelID
            let refolded = try Self.quizDaysFromFirstUnderWay(of: personID, in: reading)
            let underWayFrom = refolded.days.first?.day
            let endedBefore = try Self.endedQuizDayCount(
                of: personID, before: underWayFrom, in: reading)
            var kept: [DayNumber: [QuizTopic: QuizStanding]] = [:]
            try await read.bySlices(
                of: try Self.endedQuizDays(
                    of: personID, from: first, before: underWayFrom, in: reading),
                daysASlice: daysASlice, firstSpan: 366, between: between
            ) { days in
                kept.merge(
                    try Self.keptStandings(of: personID, on: days, in: reading, fetched: fetched)
                ) { first, _ in first }
            }
            return Self.ratings(
                from: first, kept: kept, refolded: refolded, endedBefore: endedBefore)
        }
    }

    /// The days, ``DayNumber`` raw values, from the person `personID`'s
    /// oldest ended quiz day from `first` on to their newest before
    /// `before`, of those holding an answer the quiz names, read in
    /// `reading` through the (person, day) index; nil without one.
    private static func endedQuizDays(
        of personID: PersistentIdentifier, from first: DayNumber, before: DayNumber?,
        in reading: ModelContext
    ) throws -> Range<Int>? {
        let (start, end) = (first.rawValue, before?.rawValue ?? .max)
        func edge(newest: Bool) throws -> Int? {
            var edge = FetchDescriptor<QuizDay>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID && $0.dayValue >= start
                        && $0.dayValue < end && $0.endedAt != nil && $0.namedAnswerCount > 0
                },
                sortBy: [SortDescriptor(\.dayValue, order: newest ? .reverse : .forward)])
            edge.fetchLimit = 1
            edge.propertiesToFetch = [\.dayValue]
            return try reading.fetch(edge).first?.dayValue
        }
        guard let oldest = try edge(newest: false), let newest = try edge(newest: true)
        else { return nil }
        return oldest..<newest + 1
    }
}
