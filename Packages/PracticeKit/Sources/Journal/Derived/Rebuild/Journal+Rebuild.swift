import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// Whether what is derived of `person` was built with this build's
    /// folds (``derivedFactsFingerprint``), so it reads; if not, every
    /// derived read of theirs throws ``Failure/derivedFactsUpdating``
    /// until ``rebuildDerivedFacts(for:sessionsASlice:between:progress:)``
    /// has ended.
    public func derivedFactsAreCurrent(for person: Person) -> Bool {
        person.derivedFactsFingerprint == Self.derivedFactsFingerprint
    }

    /// Throws ``Failure/derivedFactsUpdating`` unless what is derived of
    /// `person` was built with this build's folds: every derived read
    /// asks first.
    func checkDerivedFactsCurrent(of person: Person) throws {
        guard derivedFactsAreCurrent(for: person) else { throw Failure.derivedFactsUpdating }
    }

    /// Forgets which folds built what is derived of `person`, as if an
    /// earlier build had built it: their derived reads wait for a rebuild.
    /// For tests, and the app's UI tests.
    @_spi(DerivedFactsTesting)
    public func forgetDerivedFactsFingerprint(of person: Person) throws {
        try write { person.derivedFactsFingerprint = nil }
    }

    /// Writes everything derived of `person` afresh with this build's
    /// folds, then keeps their fingerprint, so their derived reads read
    /// again: their days' summaries a few sessions' days at a time,
    /// oldest first, every day of theirs in one range or another, each
    /// range one write (`rederive`); each song they placed's whole
    /// reviews from scratch, a write a song; and their quiz days' standings
    /// a few days at a time, oldest first. A slice holds whole days, about
    /// 25 ms of them, or `sessionsASlice` sessions' days. After each write
    /// `between` runs (by default the main actor runs anything else
    /// there), and `progress` says how far it has come. Each write is a
    /// function of the rows at its turn, so a write landing between two
    /// leaves nothing a later one gets wrong, and a rebuild cut short
    /// starts again from the beginning. Throws `CancellationError` once
    /// its task is cancelled, or the person's removal begins, which waits
    /// for its end.
    public func rebuildDerivedFacts(
        for person: Person, sessionsASlice: Int? = nil,
        between: () async throws -> Void = { await Task.yield() },
        progress: (DerivedFacts.Progress) -> Void = { _ in }
    ) async throws {
        try await readAtLength(of: person) { read in
            guard try !idsOfPeopleRemoved().contains(person.id) else { throw CancellationError() }
            var run = try DerivedFactsRebuild(
                of: person, read: read, in: readingContext(), sessionsASlice: sessionsASlice)
            progress(run.progress)
            try await rebuildDaySummaries(&run, between: between, progress: progress)
            try await rebuildReviewFacts(&run, between: between, progress: progress)
            try await rebuildQuizStandings(&run, between: between, progress: progress)
            try await run.nextTurn(after: between)
            try write { person.derivedFactsFingerprint = Self.derivedFactsFingerprint }
        }
    }

    /// Folds `run`'s person's days afresh, oldest first, a slice of whole
    /// days a write, from the first day there is to the last.
    private func rebuildDaySummaries(
        _ run: inout DerivedFactsRebuild, between: () async throws -> Void,
        progress: (DerivedFacts.Progress) -> Void
    ) async throws {
        var first = Int.min
        var size = SliceSize()
        while true {
            try await run.nextTurn(after: between)
            let began = ContinuousClock.now
            let end = try run.endOfSessionDays(from: first, slice: run.slice(size))
            try write { try rederiveFromSaved(run.person, on: .range(first..<end)) }
            run.done += try run.sessionCount(on: first..<end)
            progress(run.progress)
            size.adjust(took: ContinuousClock.now - began)
            guard end < Int.max else { return }
            first = end
        }
    }

    /// Counts the whole reviews of each song `run`'s person placed from
    /// scratch, a write a song.
    private func rebuildReviewFacts(
        _ run: inout DerivedFactsRebuild, between: () async throws -> Void,
        progress: (DerivedFacts.Progress) -> Void
    ) async throws {
        for song in run.songs {
            try await run.nextTurn(after: between)
            try write {
                for row in try progressRows(ofSong: song, for: run.personID) {
                    try refreshReviewFacts(of: row)
                }
            }
            run.done += 1
            progress(run.progress)
        }
    }

    /// Folds `run`'s person's quiz days afresh, oldest first, a slice of
    /// days a write, each on the end of the day before as the last slice
    /// left it.
    private func rebuildQuizStandings(
        _ run: inout DerivedFactsRebuild, between: () async throws -> Void,
        progress: (DerivedFacts.Progress) -> Void
    ) async throws {
        var first = Int.min
        var size = SliceSize()
        while true {
            try await run.nextTurn(after: between)
            let began = ContinuousClock.now
            let end = try run.endOfQuizDays(from: first, slice: run.slice(size))
            try write {
                let kept = try rederiveQuiz(run.person, on: first..<end)
                try forgetLatestAnswers(of: run.person, on: first..<end, butOf: kept)
            }
            run.done += try run.quizDayCount(on: first..<end)
            progress(run.progress)
            size.adjust(took: ContinuousClock.now - began)
            guard end < Int.max else { return }
            first = end
        }
    }
}

/// What a rebuild of one person's derived rows reads to slice them, in a
/// context of its own that never saves, how far it has come, and its
/// turns: before every write but its first, the caller's `between`, then
/// a check for its cancellation.
@MainActor
private struct DerivedFactsRebuild {
    let person: Person
    let personID: PersistentIdentifier
    /// The songs the person placed, by their records.
    let songs: [PersistentIdentifier]
    private let read: LongRead
    private let reading: ModelContext
    private let sessionsASlice: Int?
    private let total: Int
    private var hasWritten = false
    var done = 0

    init(
        of person: Person, read: LongRead, in reading: ModelContext, sessionsASlice: Int?
    ) throws {
        self.person = person
        self.read = read
        self.reading = reading
        self.sessionsASlice = sessionsASlice
        let personID = person.persistentModelID
        self.personID = personID
        var placed: [PersistentIdentifier] = []
        for row in try reading.fetch(
            FetchDescriptor<SongProgress>(
                predicate: #Predicate { $0.person.persistentModelID == personID }))
        where !placed.contains(row.song.persistentModelID) {
            placed.append(row.song.persistentModelID)
        }
        songs = placed
        total =
            try reading.fetchCount(FetchDescriptor(predicate: Self.endedSessions(of: personID)))
            + placed.count
            + reading.fetchCount(FetchDescriptor(predicate: Self.endedQuizDays(of: personID)))
    }

    /// How far it has come.
    var progress: DerivedFacts.Progress {
        DerivedFacts.Progress(done: min(done, total), of: total)
    }

    /// Waits for the next write's turn.
    mutating func nextTurn(after between: () async throws -> Void) async throws {
        if hasWritten { try await between() }
        try read.checkCancellation()
        hasWritten = true
    }

    /// The sessions' or quiz days' worth a slice holds: `sessionsASlice`,
    /// or as many as `size` says fit.
    func slice(_ size: SliceSize) -> Int {
        max(sessionsASlice ?? size.sessions, 1)
    }

    /// The day after the last of the next `slice` of the person's ended
    /// sessions from the day `first` on, by their day, so a slice holds
    /// whole days; past every day when none is left.
    func endOfSessionDays(from first: Int, slice: Int) throws -> Int {
        var descriptor = FetchDescriptor(
            predicate: Self.endedSessions(of: personID, on: first..<Int.max),
            sortBy: [SortDescriptor(\PracticeSession.dayValue)])
        descriptor.fetchLimit = slice
        descriptor.propertiesToFetch = [\.dayValue]
        guard let last = try reading.fetch(descriptor).last else { return Int.max }
        return last.dayValue + 1
    }

    /// The day after the last of the next `slice` of the person's ended
    /// quiz days from the day `first` on; past every day when none is
    /// left.
    func endOfQuizDays(from first: Int, slice: Int) throws -> Int {
        var descriptor = FetchDescriptor(
            predicate: Self.endedQuizDays(of: personID, on: first..<Int.max),
            sortBy: [SortDescriptor(\QuizDay.dayValue)])
        descriptor.fetchLimit = slice
        descriptor.propertiesToFetch = [\.dayValue]
        guard let last = try reading.fetch(descriptor).last else { return Int.max }
        return last.dayValue + 1
    }

    /// How many of the person's ended sessions `days` hold.
    func sessionCount(on days: Range<Int>) throws -> Int {
        try reading.fetchCount(
            FetchDescriptor(predicate: Self.endedSessions(of: personID, on: days)))
    }

    /// How many of the person's ended quiz days `days` hold.
    func quizDayCount(on days: Range<Int>) throws -> Int {
        try reading.fetchCount(
            FetchDescriptor(predicate: Self.endedQuizDays(of: personID, on: days)))
    }

    /// The person `personID`'s ended sessions on `days`, through their
    /// (person, day) index.
    private static func endedSessions(
        of personID: PersistentIdentifier, on days: Range<Int> = Int.min..<Int.max
    ) -> Predicate<PracticeSession> {
        let (first, end) = (days.lowerBound, days.upperBound)
        return #Predicate {
            $0.person.persistentModelID == personID && $0.dayValue >= first && $0.dayValue < end
                && $0.endedAt != nil
        }
    }

    /// The person `personID`'s ended quiz days on `days`, through their
    /// (person, day) index.
    private static func endedQuizDays(
        of personID: PersistentIdentifier, on days: Range<Int> = Int.min..<Int.max
    ) -> Predicate<QuizDay> {
        let (first, end) = (days.lowerBound, days.upperBound)
        return #Predicate {
            $0.person.persistentModelID == personID && $0.dayValue >= first && $0.dayValue < end
                && $0.endedAt != nil
        }
    }
}
