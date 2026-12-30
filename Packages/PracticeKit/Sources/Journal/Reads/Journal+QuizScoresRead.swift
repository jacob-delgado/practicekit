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
            var slices = QuizScoreSlices(
                of: person.persistentModelID, before: day, daysASlice: daysASlice,
                in: readingContext(), fetched: fetched)
            var scores: [QuizDayScore] = []
            while let slice = try slices.next() {
                scores += slice
                try read.checkCancellation()
                try await between()
            }
            return scores
        }
    }
}

/// A person's ended quiz days' scores read a span of days at a time,
/// oldest first, through the (person, day) index.
@MainActor
private struct QuizScoreSlices {
    private let person: PersistentIdentifier
    private let end: Int
    private let fixedSpan: Int?
    private let reading: ModelContext
    /// Told how many rows each slice fetched.
    private let fetched: (Int) -> Void
    /// The first day of the next slice, once the oldest day is found.
    private var cursor: Int?
    private var span = DaySpan(days: 366)

    /// The slices of the scores of the person `personID` before `day`,
    /// `daysASlice` days each, or as long as ``SliceSize/aim`` allows,
    /// read in `reading`, each one's rows fetched told to `fetched`.
    init(
        of personID: PersistentIdentifier, before day: DayNumber, daysASlice: Int?,
        in reading: ModelContext, fetched: @escaping (Int) -> Void
    ) {
        person = personID
        end = day.rawValue
        fixedSpan = daysASlice
        self.reading = reading
        self.fetched = fetched
    }

    /// The next slice's scores, oldest first; nil past the last day.
    mutating func next() throws -> [QuizDayScore]? {
        if cursor == nil {
            guard let oldest = try oldestDay() else { return nil }
            cursor = oldest
        }
        guard let start = cursor, start < end else { return nil }
        let began = ContinuousClock.now
        let days = start..<min(start + (fixedSpan ?? span.days), end)
        let scores = try scores(on: days)
        cursor = days.upperBound
        span.adjust(took: ContinuousClock.now - began)
        return scores
    }

    /// The scores of `days`, ``DayNumber`` raw values, oldest first.
    private func scores(on days: Range<Int>) throws -> [QuizDayScore] {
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

    /// The person's oldest ended quiz day before the end, a raw value;
    /// nil without one.
    private func oldestDay() throws -> Int? {
        let (personID, end) = (person, end)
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
