import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// The scores of `person`'s ended quiz days before `day` that hold an
    /// answer the quiz names, oldest first: the days before those
    /// ``quizSums(of:from:)`` reads, for a streak as long as a decade. As
    /// a long read, a span of days a slice, three columns of a row a day
    /// alone in a context that never saves, with `between` after each
    /// slice: a decade of daily quizzes read at once held the main actor
    /// past the bar. A slice spans `daysASlice` days, or about
    /// ``SliceSize/aim`` of them. Throws ``Failure/derivedFactsUpdating``
    /// while what it reads is rebuilt, and `CancellationError` once its
    /// task is cancelled or `person`'s removal begins.
    public func quizScores(
        of person: Person, before day: DayNumber, daysASlice: Int? = nil,
        between: () async throws -> Void = { await Task.yield() }
    ) async throws -> [QuizDayScore] {
        try await quizScores(
            of: person, before: day, daysASlice: daysASlice, between: between, fetched: { _ in })
    }

    /// ``quizScores(of:before:daysASlice:between:)``, telling `fetched`
    /// how many rows each slice fetched, for a test to count: the rows
    /// of its span alone, never the whole history filtered after.
    package func quizScores(
        of person: Person, before day: DayNumber, daysASlice: Int? = nil,
        between: () async throws -> Void, fetched: @escaping (Int) -> Void
    ) async throws -> [QuizDayScore] {
        try checkDerivedFactsCurrent(of: person)
        return try await readAtLength(of: person) { read in
            let rows = QuizScoreRows(of: person.persistentModelID, reading: readingContext())
            let end = day.rawValue
            var scores: [QuizDayScore] = []
            try await read.bySlices(
                of: try rows.oldestDay(before: end).map { $0..<end },
                daysASlice: daysASlice, firstSpan: 366, between: between
            ) { days in
                scores += try rows.scores(on: days, fetched: fetched)
            }
            return scores
        }
    }
}

/// A person's ended quiz days' scores, as a long read fetches them a
/// span of days at a time, through the (person, day) index
/// (``LongRead/bySlices(of:daysASlice:firstSpan:between:_:)``).
@MainActor
private struct QuizScoreRows {
    private let person: PersistentIdentifier
    private let reading: ModelContext

    /// The scores of the person `personID`, read in `reading`.
    init(of personID: PersistentIdentifier, reading: ModelContext) {
        person = personID
        self.reading = reading
    }

    /// The scores of `days`, ``DayNumber`` raw values, oldest first, how
    /// many told to `fetched`.
    func scores(on days: Range<Int>, fetched: (Int) -> Void) throws -> [QuizDayScore] {
        let (personID, first, end) = (person, days.lowerBound, days.upperBound)
        var descriptor = FetchDescriptor<QuizDay>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.dayValue >= first
                    && $0.dayValue < end && $0.endedAt != nil && $0.namedAnswerCount > 0
            },
            sortBy: [SortDescriptor(\.dayValue)])
        descriptor.propertiesToFetch = [\.dayValue, \.namedAnswerCount, \.rightAnswerCount]
        let days = try reading.fetch(descriptor)
        fetched(days.count)
        return days.map {
            QuizDayScore(day: $0.day, named: $0.namedAnswerCount, right: $0.rightAnswerCount)
        }
    }

    /// The person's oldest ended quiz day before `end`, a raw value; nil
    /// without one.
    func oldestDay(before end: Int) throws -> Int? {
        let personID = person
        var oldest = FetchDescriptor<QuizDay>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.dayValue < end
                    && $0.endedAt != nil && $0.namedAnswerCount > 0
            },
            sortBy: [SortDescriptor(\.dayValue)])
        oldest.fetchLimit = 1
        oldest.propertiesToFetch = [\.dayValue]
        return try reading.fetch(oldest).first?.dayValue
    }
}
