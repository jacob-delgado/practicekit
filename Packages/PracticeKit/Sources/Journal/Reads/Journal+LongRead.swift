import Foundation
import SwiftData

/// A read too long for one turn of the main actor, cut into slices (the
/// Journal guide, *A read too long for one turn*).
extension Journal {
    /// Cancels `reader`'s long read in flight, if it has one, and returns
    /// once it has none: a read of its that began meanwhile is cancelled
    /// too.
    func cancelLongRead(of reader: LongReader) async {
        while let read = longReads[reader] {
            read.cancel()
            await read.ended()
        }
    }

    /// Cancels every reader's long read in flight, and returns once none
    /// is: one that began meanwhile is cancelled too.
    func cancelLongReads() async {
        while let read = longReads.values.first {
            for read in longReads.values { read.cancel() }
            await read.ended()
        }
    }

    /// Runs `read` as `reader`'s one long read in flight, once the one it
    /// had has ended: a newer read of another reader's leaves it alone.
    private func readAtLength<Value>(
        as reader: LongReader, _ read: (LongRead) async throws -> Value
    ) async throws -> Value {
        await cancelLongRead(of: reader)
        let longRead = LongRead()
        longReads[reader] = longRead
        defer {
            if longReads[reader] === longRead { longReads[reader] = nil }
            longRead.end()
        }
        return try await read(longRead)
    }

    /// As `reader`'s long read, hands `each` the sessions of `slicing`'s,
    /// a person's finished sessions begun before an end, a few at a time,
    /// oldest first, and `sessionsRead` how far it has come after each
    /// slice; between slices the main actor runs anything else. It reads
    /// in a context of its own that never saves, so it changes nothing,
    /// and each slice is fetched afresh, so a row deleted between slices
    /// is never read. A session handed to `each` is good
    /// only during that call: keep values, never the session. Throws
    /// `CancellationError` once its task is cancelled, a newer long read
    /// of `reader`'s begins, or a removal does.
    func readSliceBySlice(
        as reader: LongReader, _ slicing: SessionSlicing, calendar: Calendar,
        each: ([PracticeSession]) throws -> Void, sessionsRead: (SessionsRead) -> Void
    ) async throws {
        try await readAtLength(as: reader) { read in
            try await readSliceBySlice(
                slicing, calendar: calendar, cancelled: { read.isCancelled }, each: each,
                sessionsRead: sessionsRead)
        }
    }

    private func readSliceBySlice(
        _ slicing: SessionSlicing, calendar: Calendar, cancelled: () -> Bool,
        each: ([PracticeSession]) throws -> Void, sessionsRead: (SessionsRead) -> Void
    ) async throws {
        let reading = ModelContext(container)
        reading.autosaveEnabled = false
        let total = try slicing.count(in: reading)
        var cursor = PageCursor<UUID>(from: .distantPast)
        var size = SliceSize()
        var done = 0
        while true {
            if cancelled() { throw CancellationError() }
            try Task.checkCancellation()
            let began = ContinuousClock.now
            let sessions = try slicing.sessions(after: cursor, count: size.sessions, in: reading)
            guard let last = sessions.last?.startedAt else { return }
            try each(sessions)
            cursor.move(past: sessions.map { ($0.id, $0.startedAt) })
            done += sessions.count
            let month = calendar.dateInterval(of: .month, for: last)?.start ?? last
            sessionsRead(SessionsRead(done: done, total: max(total, done), month: month))
            size.adjust(took: ContinuousClock.now - began)
            await Task.yield()
        }
    }
}

/// The fetches of one long read of a person's finished sessions begun
/// before an end.
struct SessionSlicing {
    let person: PersistentIdentifier
    let end: Date

    /// `person`'s finished sessions begun before `end`.
    init(of person: Person, before end: Date) {
        self.person = person.persistentModelID
        self.end = end
    }

    /// How many sessions there are to read.
    func count(in reading: ModelContext) throws -> Int {
        let (personID, end) = (person, end)
        return try reading.fetchCount(
            FetchDescriptor<PracticeSession>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID && $0.startedAt < end
                        && $0.endedAt != nil
                }))
    }

    /// The next `count` sessions past `cursor`, oldest first, with their
    /// steps and the steps' reps.
    func sessions(
        after cursor: PageCursor<UUID>, count: Int, in reading: ModelContext
    ) throws -> [PracticeSession] {
        let (personID, end, after, readAtIt) = (person, end, cursor.edge, cursor.readAtIt)
        let inRange = #Predicate<PracticeSession> {
            $0.person.persistentModelID == personID && $0.startedAt >= after
                && $0.startedAt < end
        }
        let finishedAndNew = #Predicate<PracticeSession> {
            $0.endedAt != nil && !readAtIt.contains($0.id)
        }
        var descriptor = FetchDescriptor<PracticeSession>(
            predicate: #Predicate { inRange.evaluate($0) && finishedAndNew.evaluate($0) },
            sortBy: [SortDescriptor(\.startedAt)])
        descriptor.fetchLimit = count
        return try Journal.withReps(descriptor, in: reading)
    }
}

extension Journal {
    /// The sessions `descriptor` fetches in `reading`, with their steps
    /// and the steps' reps: one fetch for the sessions and their steps,
    /// one for every step's reps, where faulting them in step by step took
    /// a fetch a step.
    nonisolated static func withReps(
        _ descriptor: FetchDescriptor<PracticeSession>, in reading: ModelContext
    ) throws -> [PracticeSession] {
        var descriptor = descriptor
        descriptor.relationshipKeyPathsForPrefetching = [\.steps]
        let sessions = try reading.fetch(descriptor)
        let ids = sessions.map(\.persistentModelID)
        var steps = FetchDescriptor<SessionStep>(
            predicate: #Predicate { ids.contains($0.session.persistentModelID) })
        steps.relationshipKeyPathsForPrefetching = [\.reps]
        _ = try reading.fetch(steps)
        return sessions
    }
}
