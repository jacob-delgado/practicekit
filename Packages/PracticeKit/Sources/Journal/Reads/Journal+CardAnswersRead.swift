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
            let rows = CardAnswerRows(of: person.persistentModelID, reading: readingContext())
            var answers: [CardAnswer.Kept] = []
            try await read.bySlices(
                of: try rows.firstAnswer(in: interval).map { $0..<interval.end },
                daysASlice: daysASlice, firstSpan: 32, between: between
            ) { span in
                answers += try rows.answers(in: span, fetched: fetched)
            }
            return answers
        }
    }
}

/// A person's flash card answers, as a long read fetches them a span of
/// days at a time (``LongRead/bySlices(of:daysASlice:firstSpan:between:_:)``).
@MainActor
private struct CardAnswerRows {
    private let person: PersistentIdentifier
    private let reading: ModelContext

    /// The answers of the person `personID`, read in `reading`.
    init(of personID: PersistentIdentifier, reading: ModelContext) {
        person = personID
        self.reading = reading
    }

    /// The answers given in `span`, oldest first, how many told to
    /// `fetched`.
    func answers(in span: Range<Date>, fetched: (Int) -> Void) throws -> [CardAnswer.Kept] {
        let (personID, from, to) = (person, span.lowerBound, span.upperBound)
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

    /// When the person's first answer in `interval` was given; nil
    /// without one.
    func firstAnswer(in interval: DateInterval) throws -> Date? {
        let (personID, start, end) = (person, interval.start, interval.end)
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
