import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// Every day `person` practiced, as ``practiceDays(for:in:calendar:)``
    /// counts one: a finished session with practice in it, play counted
    /// as practice or a lesson, each on the day it counts for, a day kept
    /// after today's here too. As a long read, newest first, a span of
    /// days a slice, the days' values alone in a context that never
    /// saves, with `between` after each slice: a decade of daily practice
    /// is thousands of sessions, which read whole held the main actor for
    /// most of a fifth of a second. Throws `CancellationError` once its
    /// task is cancelled or `person`'s removal begins.
    public func everyPracticeDay(
        of person: Person, between: () async throws -> Void = { await Task.yield() }
    ) async throws -> Set<DayNumber> {
        try await readAtLength(of: person) { read in
            var slices = PracticeDaySlices(of: person.persistentModelID, in: readingContext())
            var practiced: Set<DayNumber> = []
            while let days = try slices.next() {
                practiced.formUnion(days)
                try read.checkCancellation()
                try await between()
            }
            return practiced
        }
    }
}

/// A person's practice days read a span of days at a time, newest first:
/// their sessions with practice in them, play counted as practice and
/// lessons, each through its (person, day) index.
@MainActor
private struct PracticeDaySlices {
    private let person: PersistentIdentifier
    private let reading: ModelContext
    private var range: ClosedRange<Int>?
    /// The day after the next slice's last.
    private var cursor: Int?
    private var span = DaySpan(days: 366)

    /// The slices of the practice days of the person `personID`, read in
    /// `reading`.
    init(of personID: PersistentIdentifier, in reading: ModelContext) {
        person = personID
        self.reading = reading
    }

    /// The next slice's practice days; nil past the oldest.
    mutating func next() throws -> Set<DayNumber>? {
        if range == nil {
            guard let oldest = try edge(newest: false), let newest = try edge(newest: true)
            else { return nil }
            range = oldest...newest
            cursor = newest + 1
        }
        guard let end = cursor, let oldest = range?.lowerBound, end > oldest else { return nil }
        let began = ContinuousClock.now
        let days = max(end - span.days, oldest)..<end
        let practiced = try practiceDays(on: days)
        cursor = days.lowerBound
        span.adjust(took: ContinuousClock.now - began)
        return practiced
    }

    /// The practice days of `days`, ``DayNumber`` raw values.
    private func practiceDays(on days: Range<Int>) throws -> Set<DayNumber> {
        let (personID, first, end) = (person, days.lowerBound, days.upperBound)
        var sessions = FetchDescriptor<PracticeSession>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.dayValue >= first
                    && $0.dayValue < end && $0.endedAt != nil
            })
        sessions.propertiesToFetch = [
            \.dayValue, \.startedAt, \.endedAt, \.pausedSeconds, \.tuningSeconds,
        ]
        var plays = FetchDescriptor<PlayTime>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.dayValue >= first
                    && $0.dayValue < end && $0.countsAsPractice
            })
        plays.propertiesToFetch = [\.dayValue]
        var lessons = FetchDescriptor<LessonDay>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.dayValue >= first
                    && $0.dayValue < end
            })
        lessons.propertiesToFetch = [\.dayValue]
        return Set(try reading.fetch(sessions).filter(\.countsAsPractice).map(\.day))
            .union(try reading.fetch(plays).map(\.day))
            .union(try reading.fetch(lessons).map(\.day))
    }

    /// The person's newest day with a session, a play or a lesson, or
    /// their oldest.
    private func edge(newest: Bool) throws -> Int? {
        let personID = person
        let order: SortOrder = newest ? .reverse : .forward
        var session = FetchDescriptor<PracticeSession>(
            predicate: #Predicate { $0.person.persistentModelID == personID && $0.endedAt != nil },
            sortBy: [SortDescriptor(\.dayValue, order: order)])
        session.fetchLimit = 1
        var play = FetchDescriptor<PlayTime>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.countsAsPractice
            },
            sortBy: [SortDescriptor(\.dayValue, order: order)])
        play.fetchLimit = 1
        var lesson = FetchDescriptor<LessonDay>(
            predicate: #Predicate { $0.person.persistentModelID == personID },
            sortBy: [SortDescriptor(\.dayValue, order: order)])
        lesson.fetchLimit = 1
        let edges = [
            try reading.fetch(session).first?.dayValue, try reading.fetch(play).first?.dayValue,
            try reading.fetch(lesson).first?.dayValue,
        ].compactMap(\.self)
        return newest ? edges.max() : edges.min()
    }
}
