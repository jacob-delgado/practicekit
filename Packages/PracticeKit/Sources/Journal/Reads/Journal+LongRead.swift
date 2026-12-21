import Foundation
import SwiftData

/// A read too long for one turn of the main actor, cut into slices (the
/// Journal guide, *A read too long for one turn*).
extension Journal {
    /// Cancels the long read in flight, if one is, and returns once none
    /// is: a read that began while this one waited is cancelled too.
    func cancelLongRead() async {
        while let read = longRead {
            read.cancel()
            await read.ended()
        }
    }

    /// Hands `each` `person`'s finished sessions begun before `end`, a few
    /// at a time, oldest first, and `sessionsRead` how far it has come
    /// after each slice; between slices the main actor runs anything
    /// else. It reads in a context of its own that never saves, so it
    /// changes nothing, and each slice is fetched afresh, so a row deleted
    /// between slices is never read. A session handed to `each` is good
    /// only during that call: keep values, never the session. Throws
    /// `CancellationError` once its task is cancelled, a newer long read
    /// begins, or a removal does.
    func readSliceBySlice(
        of person: Person, before end: Date, calendar: Calendar,
        each: ([PracticeSession]) throws -> Void, sessionsRead: (SessionsRead) -> Void
    ) async throws {
        await cancelLongRead()
        let read = LongRead()
        longRead = read
        defer {
            if longRead === read { longRead = nil }
            read.end()
        }
        let reading = ModelContext(container)
        reading.autosaveEnabled = false
        let slicing = SessionSlicing(person: person.persistentModelID, end: end)
        let total = try slicing.count(in: reading)
        var cursor = PageCursor<UUID>(from: .distantPast)
        var size = SliceSize()
        var done = 0
        while true {
            if read.isCancelled { throw CancellationError() }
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
private struct SessionSlicing {
    let person: PersistentIdentifier
    let end: Date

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
