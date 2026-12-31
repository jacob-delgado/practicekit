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
            var slices = QuizStandingSlices(
                of: personID, from: first, before: underWayFrom, daysASlice: daysASlice,
                in: reading, fetched: fetched)
            var kept: [DayNumber: [QuizTopic: QuizStanding]] = [:]
            while let slice = try slices.next() {
                kept.merge(slice) { first, _ in first }
                try read.checkCancellation()
                try await between()
            }
            return Self.ratings(
                from: first, kept: kept, refolded: refolded, endedBefore: endedBefore)
        }
    }
}

/// The standings a person's ended quiz days keep, of those holding an
/// answer the quiz names, read a span of days at a time, oldest first,
/// through the (person, day) index, up to a day the read folds itself.
@MainActor
private struct QuizStandingSlices {
    private let person: PersistentIdentifier
    private let first: Int
    /// The day the slices stop before, a raw value: the first under way
    /// as the read began, folded from its answers instead.
    private let before: Int
    private let fixedSpan: Int?
    private let reading: ModelContext
    /// Told how many days each slice fetched.
    private let fetched: (Int) -> Void
    /// The first day of the next slice and the day after the last,
    /// once found.
    private var cursor: Int?
    private var end: Int?
    private var span = DaySpan(days: 366)

    /// The slices of the standings of the person `personID` from `first`
    /// on, up to `before` if any, `daysASlice` days each, or as long as
    /// ``SliceSize/aim`` allows, read in `reading`, each one's days
    /// fetched told to `fetched`.
    init(
        of personID: PersistentIdentifier, from first: DayNumber, before: DayNumber?,
        daysASlice: Int?, in reading: ModelContext, fetched: @escaping (Int) -> Void
    ) {
        person = personID
        self.first = first.rawValue
        self.before = before?.rawValue ?? .max
        fixedSpan = daysASlice
        self.reading = reading
        self.fetched = fetched
    }

    /// The next slice's standings, by day; nil past the last day.
    mutating func next() throws -> [DayNumber: [QuizTopic: QuizStanding]]? {
        if cursor == nil {
            guard let oldest = try edgeDay(newest: false), let newest = try edgeDay(newest: true)
            else { return nil }
            (cursor, end) = (oldest, min(newest + 1, before))
        }
        guard let start = cursor, let end, start < end else { return nil }
        let began = ContinuousClock.now
        let days = start..<min(start + (fixedSpan ?? span.days), end)
        let standings = try standings(on: days)
        cursor = days.upperBound
        span.adjust(took: ContinuousClock.now - began)
        return standings
    }

    /// The standings `days`, ``DayNumber`` raw values, keep, by day.
    private func standings(on days: Range<Int>) throws -> [DayNumber: [QuizTopic: QuizStanding]] {
        try Journal.keptStandings(of: person, on: days, in: reading, fetched: fetched)
    }

    /// The person's oldest, or newest, ended quiz day from the first on
    /// that holds an answer the quiz names, a raw value; nil without one.
    private func edgeDay(newest: Bool) throws -> Int? {
        let (personID, first) = (person, first)
        var edge = FetchDescriptor<QuizDay>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.dayValue >= first
                    && $0.endedAt != nil && $0.namedAnswerCount > 0
            },
            sortBy: [SortDescriptor(\.dayValue, order: newest ? .reverse : .forward)])
        edge.fetchLimit = 1
        edge.propertiesToFetch = [\.dayValue]
        return try reading.fetch(edge).first?.dayValue
    }
}
