import Foundation
import SwiftData

extension Journal {
    /// `person`'s flash card answers in `interval`, in the order given,
    /// as values. As a long read, a span of days a slice from the first
    /// answer in `interval` on, alone in a context that never saves, with
    /// `between` after each slice: Progress's All reads every answer
    /// ever, tens of thousands over a decade, which read at once held the
    /// main actor past the bar, and read in the writing context stayed
    /// registered there and slowed each save after. A slice spans
    /// `daysASlice` days, or about ``SliceSize/aim`` of them. Throws
    /// `CancellationError` once its task is cancelled or `person`'s
    /// removal begins.
    public func cardAnswers(
        for person: Person, in interval: DateInterval, daysASlice: Int? = nil,
        between: () async throws -> Void = { await Task.yield() }
    ) async throws -> [CardAnswer.Kept] {
        try await cardAnswers(
            for: person, in: interval, daysASlice: daysASlice, between: between,
            fetched: { _ in })
    }

    /// ``cardAnswers(for:in:daysASlice:between:)``, telling `fetched` how
    /// many rows each slice fetched, for a test to count: the rows of its
    /// span alone, never the whole history filtered after.
    package func cardAnswers(
        for person: Person, in interval: DateInterval, daysASlice: Int? = nil,
        between: () async throws -> Void, fetched: @escaping (Int) -> Void
    ) async throws -> [CardAnswer.Kept] {
        try await readAtLength(of: person) { read in
            var slices = CardAnswerSlices(
                of: person.persistentModelID, in: interval, daysASlice: daysASlice,
                reading: readingContext(), fetched: fetched)
            var answers: [CardAnswer.Kept] = []
            while let slice = try slices.next() {
                answers += slice
                try read.checkCancellation()
                try await between()
            }
            return answers
        }
    }
}

/// A person's flash card answers in a time read a span of days at a
/// time, oldest first.
@MainActor
private struct CardAnswerSlices {
    private static let dayLength: TimeInterval = 86_400

    private let person: PersistentIdentifier
    private let end: Date
    private let fixedSpan: Int?
    private let reading: ModelContext
    /// Told how many rows each slice fetched.
    private let fetched: (Int) -> Void
    /// When the next slice starts, once the first answer is found.
    private var cursor: Date?
    private let start: Date
    private var span = DaySpan(days: 32)

    /// The slices of the answers of the person `personID` in `interval`,
    /// `daysASlice` days each, or as long as ``SliceSize/aim`` allows,
    /// read in `reading`, each one's rows fetched told to `fetched`.
    init(
        of personID: PersistentIdentifier, in interval: DateInterval, daysASlice: Int?,
        reading: ModelContext, fetched: @escaping (Int) -> Void
    ) {
        person = personID
        start = interval.start
        end = interval.end
        fixedSpan = daysASlice
        self.reading = reading
        self.fetched = fetched
    }

    /// The next slice's answers, oldest first; nil past the last.
    mutating func next() throws -> [CardAnswer.Kept]? {
        if cursor == nil {
            guard let first = try firstAnswer() else { return nil }
            cursor = first
        }
        guard let from = cursor, from < end else { return nil }
        let began = ContinuousClock.now
        let to = min(from + Double(fixedSpan ?? span.days) * Self.dayLength, end)
        let answers = try answers(from: from, to: to)
        cursor = to
        span.adjust(took: ContinuousClock.now - began)
        return answers
    }

    /// The answers given from `from` up to `to`, oldest first.
    private func answers(from: Date, to: Date) throws -> [CardAnswer.Kept] {
        let personID = person
        var descriptor = FetchDescriptor<CardAnswer>(
            predicate: #Predicate {
                $0.review.person.persistentModelID == personID && $0.answeredAt >= from
                    && $0.answeredAt < to
            },
            sortBy: [SortDescriptor(\.answeredAt)])
        descriptor.relationshipKeyPathsForPrefetching = [\.review]
        let answers = try reading.fetch(descriptor)
        fetched(answers.count)
        return answers.map {
            CardAnswer.Kept(cardID: $0.cardID, answeredAt: $0.answeredAt, wasRight: $0.wasRight)
        }
    }

    /// When the person's first answer in the time was given; nil without
    /// one.
    private func firstAnswer() throws -> Date? {
        let (personID, start, end) = (person, start, end)
        var first = FetchDescriptor<CardAnswer>(
            predicate: #Predicate {
                $0.review.person.persistentModelID == personID && $0.answeredAt >= start
                    && $0.answeredAt < end
            },
            sortBy: [SortDescriptor(\.answeredAt)])
        first.fetchLimit = 1
        first.propertiesToFetch = [\.answeredAt]
        return try reading.fetch(first).first?.answeredAt
    }
}
