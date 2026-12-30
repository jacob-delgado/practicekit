import Foundation
import PracticeVocabulary
import SwiftData

/// A read too long for one turn of the main actor, cut into slices (the
/// Journal guide, *A read too long for one turn*).
extension Journal {
    /// Cancels every long read in flight of the people with the IDs
    /// `people`, and returns once none is: one that began meanwhile is
    /// cancelled too. Another person's reads go on.
    func cancelLongReads(of people: Set<UUID>) async {
        while let read = longReads.first(where: { people.contains($0.person) }) {
            for read in longReads where people.contains(read.person) { read.cancel() }
            await read.ended()
        }
    }

    /// Runs `read`, of `person`'s rows, as a long read in flight, which
    /// their removal cancels and waits out. Another read leaves it alone,
    /// so two windows reading one person's screens, the same screen or
    /// two, don't end each other's; a screen's newer read cancels its
    /// older one's task. Nothing refuses a read begun for someone being
    /// removed once their removal has waited out the reads before it:
    /// each slice reads afresh, so it never reads a deleted row, though it
    /// can show them half removed; the app has switched away from them by
    /// then (``PersonSwitcher/remove(_:handingOverTo:choosing:by:)``), so
    /// no screen of theirs asks.
    func readAtLength<Value>(
        of person: Person, _ read: (LongRead) async throws -> Value
    ) async throws -> Value {
        let longRead = LongRead(of: person.id)
        longReads.append(longRead)
        defer {
            longReads.removeAll { $0 === longRead }
            longRead.end()
        }
        return try await read(longRead)
    }

    /// Runs `write`, writes too long for one turn, as a long read in
    /// flight (``readAtLength(of:_:)``), which `person`'s removal cancels
    /// and waits out, and as a long write, which leaving waits for
    /// (``longWritesEnded()``).
    func writeAtLength<Value>(
        of person: Person, _ write: (LongRead) async throws -> Value
    ) async throws -> Value {
        try await readAtLength(of: person) { read in
            longWrites.append(read)
            defer { longWrites.removeAll { $0 === read } }
            return try await write(read)
        }
    }

    /// Returns once no long write is under way: a loop's runs being
    /// marked as a section's (``markLoopRuns(over:ofSong:for:asSection:daysASlice:between:)``),
    /// a span of days a write. Quit and choosing another library wait for
    /// them, so none is left part-way, some days' runs the section's and
    /// the rest the loop's. Each is a few hundred milliseconds of writes
    /// on the main actor on a decade of a song, which a drive that hangs
    /// holds up anyway, so nothing limits the wait.
    public func longWritesEnded() async {
        while let write = longWrites.first { await write.ended() }
    }

    /// As a long read, hands `each` `person`'s finished sessions on the
    /// days that begin within `span` in `calendar`, the days they count
    /// for, a few at a time, oldest first, and `sessionsRead` how far it
    /// has come after each slice; between slices the main actor
    /// runs anything else. It reads in a context of its own that never
    /// saves, so it changes nothing, and each slice is fetched afresh, so
    /// a row deleted between slices is never read, and a write landing
    /// between them shows in part: in a slice still to come, never in one
    /// read. What it reads is as of its start, give or take the writes
    /// made meanwhile; a reader reads again to see them whole. A session
    /// handed to `each` is good only during that call: keep values, never
    /// the session. Throws `CancellationError` once its task is cancelled or
    /// `person`'s removal begins.
    public func readSliceBySlice(
        of person: Person, in span: DateInterval, calendar: Calendar,
        each: ([PracticeSession]) throws -> Void, sessionsRead: (SessionsRead) -> Void
    ) async throws {
        let days = DayNumber.rawValues(beginningIn: span, in: calendar)
        try await readAtLength(of: person) { read in
            try await readSliceBySlice(
                SessionSlicing(of: person, on: days), calendar: calendar,
                read: read, each: each, sessionsRead: sessionsRead)
        }
    }

    private func readSliceBySlice(
        _ slicing: SessionSlicing, calendar: Calendar, read: LongRead,
        each: ([PracticeSession]) throws -> Void, sessionsRead: (SessionsRead) -> Void
    ) async throws {
        let reading = readingContext()
        let total = try slicing.count(in: reading)
        var cursor = PageCursor<UUID>(from: .distantPast)
        var size = SliceSize()
        var done = 0
        while true {
            try read.checkCancellation()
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

/// The fetches of one long read of a person's finished sessions on a
/// range of days.
struct SessionSlicing {
    let person: PersistentIdentifier
    /// The raw values of the days read.
    let days: Range<Int>

    /// `person`'s finished sessions on `days`.
    init(of person: Person, on days: Range<Int>) {
        self.person = person.persistentModelID
        self.days = days
    }

    /// How many sessions there are to read.
    func count(in reading: ModelContext) throws -> Int {
        let (personID, first, end) = (person, days.lowerBound, days.upperBound)
        return try reading.fetchCount(
            FetchDescriptor<PracticeSession>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID && $0.dayValue >= first
                        && $0.dayValue < end && $0.endedAt != nil
                }))
    }

    /// The next `count` sessions past `cursor`, oldest first, with their
    /// steps and the steps' reps.
    func sessions(
        after cursor: PageCursor<UUID>, count: Int, in reading: ModelContext
    ) throws -> [PracticeSession] {
        let (personID, first, end) = (person, days.lowerBound, days.upperBound)
        let (after, readAtIt) = (cursor.edge, cursor.readAtIt)
        let inRange = #Predicate<PracticeSession> {
            $0.person.persistentModelID == personID && $0.dayValue >= first
                && $0.dayValue < end && $0.startedAt >= after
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
