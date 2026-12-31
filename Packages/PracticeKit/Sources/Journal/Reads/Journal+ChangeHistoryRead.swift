import Foundation
import SwiftData

extension Journal {
    /// ``changeHistory(for:in:)`` as a long read: `person`'s timed
    /// minutes in `interval`, every song, oldest first, a span of days a
    /// slice from the first minute in `interval` on, alone in a context
    /// that never saves, with `between` after each slice. Progress's All
    /// reads every minute ever timed, which read at once held the main
    /// actor past the bar over a decade. A slice spans `daysASlice` days,
    /// or about ``SliceSize/aim`` of them. Throws `CancellationError` once
    /// its task is cancelled or `person`'s removal begins.
    public func changeHistoryAtLength(
        for person: Person, in interval: DateInterval, daysASlice: Int? = nil,
        between: () async throws -> Void = { await Task.yield() }
    ) async throws -> [ChangeMinute] {
        try await changeHistoryAtLength(
            for: person, in: interval, daysASlice: daysASlice, between: between,
            fetched: { _ in })
    }

    /// ``changeHistoryAtLength(for:in:daysASlice:between:)``, telling
    /// `fetched` how many rows each slice fetched, for a test to count:
    /// the rows of its span alone, never the whole history filtered
    /// after.
    package func changeHistoryAtLength(
        for person: Person, in interval: DateInterval, daysASlice: Int? = nil,
        between: () async throws -> Void, fetched: @escaping (Int) -> Void
    ) async throws -> [ChangeMinute] {
        try await readAtLength(of: person) { read in
            let rows = ChangeMinuteRows(of: person.persistentModelID, reading: readingContext())
            var minutes: [ChangeMinute] = []
            try await read.bySlices(
                of: try rows.firstMinute(in: interval).map { $0..<interval.end },
                daysASlice: daysASlice, firstSpan: 32, between: between
            ) { span in
                minutes += try rows.minutes(in: span, fetched: fetched)
            }
            return minutes
        }
    }
}

/// A person's timed minutes of chord changes, as a long read fetches
/// them a span of days at a time
/// (``LongRead/bySlices(of:daysASlice:firstSpan:between:_:)``).
@MainActor
private struct ChangeMinuteRows {
    private let person: PersistentIdentifier
    private let reading: ModelContext

    /// The minutes of the person `personID`, read in `reading`.
    init(of personID: PersistentIdentifier, reading: ModelContext) {
        person = personID
        self.reading = reading
    }

    /// The minutes timed in `span`, oldest first, how many told to
    /// `fetched`.
    func minutes(in span: Range<Date>, fetched: (Int) -> Void) throws -> [ChangeMinute] {
        let (personID, from, to) = (person, span.lowerBound, span.upperBound)
        let drills = try reading.fetch(
            FetchDescriptor<ChangeDrill>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID && $0.at >= from && $0.at < to
                },
                sortBy: [SortDescriptor(\.at)]))
        fetched(drills.count)
        return drills.map { ChangeMinute(change: $0.changeID, count: $0.count, at: $0.at) }
    }

    /// When the person's first minute in `interval` was timed; nil
    /// without one.
    func firstMinute(in interval: DateInterval) throws -> Date? {
        let (personID, start, end) = (person, interval.start, interval.end)
        var first = FetchDescriptor<ChangeDrill>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.at >= start && $0.at < end
            },
            sortBy: [SortDescriptor(\.at)])
        first.fetchLimit = 1
        first.propertiesToFetch = [\.at]
        return try reading.fetch(first).first?.at
    }
}
