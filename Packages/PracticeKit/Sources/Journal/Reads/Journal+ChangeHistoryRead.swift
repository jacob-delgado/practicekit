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
            var slices = ChangeMinuteSlices(
                of: person.persistentModelID, in: interval, daysASlice: daysASlice,
                reading: readingContext(), fetched: fetched)
            var minutes: [ChangeMinute] = []
            while let slice = try slices.next() {
                minutes += slice
                try read.checkCancellation()
                try await between()
            }
            return minutes
        }
    }
}

/// A person's timed minutes of chord changes in a time, read a span of
/// days at a time, oldest first.
@MainActor
private struct ChangeMinuteSlices {
    private static let dayLength: TimeInterval = 86_400

    private let person: PersistentIdentifier
    private let start: Date
    private let end: Date
    private let fixedSpan: Int?
    private let reading: ModelContext
    /// Told how many rows each slice fetched.
    private let fetched: (Int) -> Void
    /// When the next slice starts, once the first minute is found.
    private var cursor: Date?
    private var span = DaySpan(days: 32)

    /// The slices of the minutes of the person `personID` in `interval`,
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

    /// The next slice's minutes, oldest first; nil past the last.
    mutating func next() throws -> [ChangeMinute]? {
        if cursor == nil {
            guard let first = try firstMinute() else { return nil }
            cursor = first
        }
        guard let from = cursor, from < end else { return nil }
        let began = ContinuousClock.now
        let to = min(from + Double(fixedSpan ?? span.days) * Self.dayLength, end)
        let minutes = try minutes(from: from, to: to)
        cursor = to
        span.adjust(took: ContinuousClock.now - began)
        return minutes
    }

    /// The minutes timed from `from` up to `to`, oldest first.
    private func minutes(from: Date, to: Date) throws -> [ChangeMinute] {
        let personID = person
        let drills = try reading.fetch(
            FetchDescriptor<ChangeDrill>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID && $0.at >= from && $0.at < to
                },
                sortBy: [SortDescriptor(\.at)]))
        fetched(drills.count)
        return drills.map { ChangeMinute(change: $0.changeID, count: $0.count, at: $0.at) }
    }

    /// When the person's first minute in the time was timed; nil without
    /// one.
    private func firstMinute() throws -> Date? {
        let (personID, start, end) = (person, start, end)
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
