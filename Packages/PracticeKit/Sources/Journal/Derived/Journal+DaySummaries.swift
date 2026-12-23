import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// `person`'s day summaries on `days`, as saved: each song's day they
    /// practiced or ran it through, and each section's with a speed, in
    /// ended sessions. A row a day at most for each song and section,
    /// through their (person, song, day) index, never a history; read in
    /// a context of their own with their songs, so a long range's rows
    /// never stay in the writing context, where every save pays for each.
    /// Throws ``Failure/derivedFactsUpdating`` while they are rebuilt.
    public func daySummaries(
        of person: Person, days: ClosedRange<DayNumber>
    ) throws -> DaySummaries {
        try checkDerivedFactsCurrent(of: person)
        let span = SummaryDays.range(DayNumber.rawValues(of: days))
        var songRows = span.songRows(of: person.persistentModelID)
        songRows.relationshipKeyPathsForPrefetching = [\.song]
        var sectionRows = span.sectionRows(of: person.persistentModelID)
        sectionRows.relationshipKeyPathsForPrefetching = [\.song]
        let reading = readingContext()
        return Self.daySummaries(
            kept: try reading.fetch(songRows), try reading.fetch(sectionRows))
    }

    /// Writes `person`'s day summaries on `days` afresh from their ended
    /// sessions those days, in the write under way: each row the fold
    /// gives updated in place by its key, a missing one inserted, and
    /// each the fold no longer gives deleted, one at a time. Never a
    /// delete by predicate, which commits at once, isn't undone with its
    /// write and misses rows inserted in it. A function of the rows at
    /// its turn, so a second of the same day in one write finds the
    /// first's rows. Nothing for someone being removed.
    func rederive(_ person: Person, on days: Set<DayNumber>) throws {
        guard !days.isEmpty else { return }
        try rederive(person, on: .days(days.map(\.rawValue)))
    }

    /// Writes `person`'s day summaries on `span` afresh, as the recompute
    /// of a few days does: the sessions this write grew read as they are
    /// in hand (``sessionsGrownInThisWrite()``), the rest fetched.
    func rederive(_ person: Person, on span: SummaryDays) throws {
        guard try !idsOfPeopleRemoved().contains(person.id) else { return }
        let personID = person.persistentModelID
        let grown = sessionsGrownInThisWrite()
        let fetched = try Self.withReps(
            Self.endedSessions(of: personID, on: span, besides: Array(grown.keys)), in: context)
        let inHand = grown.values.filter {
            $0.person.persistentModelID == personID && $0.endedAt != nil
                && span.holds($0.dayValue)
        }
        let sessions = (fetched + inHand).sorted { $0.startedAt < $1.startedAt }
        var records = SongsOfSessions(sessions)
        try keep(Self.daySummaries(of: sessions), of: person, on: span, records: &records)
    }

    /// Writes `person`'s day summaries on `span` afresh from their
    /// sessions as saved, for a write that changes none: a rebuild's
    /// slice. The sessions are read in a throwaway context, as a long
    /// read's are: read in the writing context, a rebuild left the
    /// person's whole history registered there, and on the timed decade
    /// every save after it took ~70 ms where it took 2. Returns the runs
    /// through kept in them, oldest first, which the rebuild counts
    /// reviews on with.
    func rederiveFromSaved(_ person: Person, on span: SummaryDays) throws -> [RunFacts] {
        guard try !idsOfPeopleRemoved().contains(person.id) else { return [] }
        let reading = readingContext()
        let sessions = try Self.withReps(
            Self.endedSessions(of: person.persistentModelID, on: span), in: reading)
        var records = SongsOfSessions()
        try keep(Self.daySummaries(of: sessions), of: person, on: span, records: &records)
        return RunFacts.oldestFirst(in: sessions.flatMap(\.orderedSteps))
    }

    /// Keeps `summaries` as `person`'s day summaries on `span`.
    private func keep(
        _ summaries: DaySummaries, of person: Person, on span: SummaryDays,
        records: inout SongsOfSessions
    ) throws {
        try rederiveSongDays(summaries.songs, of: person, on: span, records: &records)
        try rederiveSectionDays(summaries.sections, of: person, on: span, records: &records)
    }

    /// Rederives `session`'s day when it has ended: a write into it after
    /// its end, as Try Again replays one.
    func rederiveIfEnded(_ session: PracticeSession) throws {
        guard session.endedAt != nil else { return }
        try rederive(session.person, on: [session.day])
    }

    /// The sessions this write inserted a step, a rep or a run through
    /// into, by id, for a fold in the write to read as they are in hand
    /// and never fetch in the writing context. On macOS 27.0.x's
    /// SwiftData, a fetch there that returns a row, itself or through a
    /// prefetch, drops its links to rows inserted in the same write, from
    /// the object in hand too: a rep kept after its session ended left its
    /// step's reps, and a run through rated then left its rep. 27.3 keeps
    /// them (the Journal guide, *Writes and reads*).
    func sessionsGrownInThisWrite() -> [PersistentIdentifier: PracticeSession] {
        var grown: [PersistentIdentifier: PracticeSession] = [:]
        for model in context.insertedModelsArray {
            let session: PracticeSession? =
                switch model {
                case let rep as RepRecord: rep.step.session
                case let run as RunThroughRecord: run.rep.step.session
                case let step as SessionStep: step.session
                default: nil
                }
            if let session { grown[session.persistentModelID] = session }
        }
        return grown
    }

    private func rederiveSongDays(
        _ days: [SongDayKey: SongDayFacts], of person: Person, on span: SummaryDays,
        records: inout SongsOfSessions
    ) throws {
        var kept: Set<SongDayKey> = []
        for row in try context.fetch(span.songRows(of: person.persistentModelID)) {
            if let facts = days[row.key], kept.insert(row.key).inserted {
                row.apply(facts)
            } else {
                context.delete(row)
            }
        }
        for (key, facts) in days where !kept.contains(key) {
            context.insert(
                SongDaySummary(
                    person: person, song: try records.record(of: key.song, in: self),
                    day: key.day, facts: facts))
        }
    }

    private func rederiveSectionDays(
        _ days: [SectionDayKey: SectionDayFacts], of person: Person, on span: SummaryDays,
        records: inout SongsOfSessions
    ) throws {
        var kept: Set<SectionDayKey> = []
        for row in try context.fetch(span.sectionRows(of: person.persistentModelID)) {
            if let facts = days[row.key], kept.insert(row.key).inserted {
                row.apply(facts)
            } else {
                context.delete(row)
            }
        }
        for (key, facts) in days where !kept.contains(key) {
            context.insert(
                SectionDaySummary(
                    person: person, song: try records.record(of: key.song, in: self),
                    section: key.section, day: key.day, facts: facts))
        }
    }

    /// The summaries the fold gives of `sessions`, ended, with the runs
    /// through kept in them: the rule every recompute and check applies,
    /// with the method's clean-in-a-row count.
    static func daySummaries(of sessions: [PracticeSession]) -> DaySummaries {
        DaySummaryFold.fold(
            sessions.map(SessionFacts.init), runs: sessions.flatMap(RunFacts.kept(in:)),
            inARow: PracticeMethod.cleanInARow)
    }

    /// The day summaries kept for the person `personID` on `span`, read
    /// in `context`: the writing context, for the check of a write's own
    /// rows before they are saved.
    static func keptDaySummaries(
        of personID: PersistentIdentifier, on span: SummaryDays, in context: ModelContext
    ) throws -> DaySummaries {
        try daySummaries(
            kept: context.fetch(span.songRows(of: personID)),
            context.fetch(span.sectionRows(of: personID)))
    }

    /// What `songRows` and `sectionRows` keep, as the fold gives it.
    static func daySummaries(
        kept songRows: [SongDaySummary], _ sectionRows: [SectionDaySummary]
    ) -> DaySummaries {
        DaySummaries(
            songs: Dictionary(songRows.map { ($0.key, $0.facts) }) { first, _ in first },
            sections: Dictionary(sectionRows.map { ($0.key, $0.facts) }) { first, _ in first })
    }

    /// The fetch of the person `personID`'s ended sessions on `span`,
    /// through their (person, day) index, but for the sessions `besides`.
    static func endedSessions(
        of personID: PersistentIdentifier, on span: SummaryDays,
        besides: [PersistentIdentifier] = []
    ) -> FetchDescriptor<PracticeSession> {
        let ended: Predicate<PracticeSession>
        switch span {
        case .days(let days):
            ended = #Predicate {
                $0.person.persistentModelID == personID && days.contains($0.dayValue)
                    && $0.endedAt != nil
            }
        case .range(let range):
            let (first, end) = (range.lowerBound, range.upperBound)
            ended = #Predicate {
                $0.person.persistentModelID == personID && $0.dayValue >= first
                    && $0.dayValue < end && $0.endedAt != nil
            }
        }
        // No term when none is left out, as at a session's end, a timed
        // write that grows none.
        let predicate =
            besides.isEmpty
            ? ended
            : #Predicate<PracticeSession> {
                ended.evaluate($0) && !besides.contains($0.persistentModelID)
            }
        return FetchDescriptor(predicate: predicate, sortBy: [SortDescriptor(\.startedAt)])
    }
}

/// The days a recompute or a read of the summaries takes, as
/// ``DayNumber`` raw values: a few named days, or a span of them.
enum SummaryDays {
    /// These days.
    case days([Int])
    /// The days in this range.
    case range(Range<Int>)

    /// Every day.
    static let ever = SummaryDays.range(Int.min..<Int.max)

    /// Whether the day whose ``DayNumber`` raw value is `day` is one of
    /// them.
    func holds(_ day: Int) -> Bool {
        switch self {
        case .days(let days): days.contains(day)
        case .range(let range): range.contains(day)
        }
    }

    /// The fetch of the person `personID`'s song summaries on them,
    /// through their (person, song, day) index.
    func songRows(of personID: PersistentIdentifier) -> FetchDescriptor<SongDaySummary> {
        switch self {
        case .days(let days):
            FetchDescriptor(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID && days.contains($0.dayValue)
                })
        case .range(let range):
            FetchDescriptor(predicate: Self.inRange(range, of: personID))
        }
    }

    /// The fetch of the person `personID`'s section summaries on them,
    /// through their (person, song, day) index.
    func sectionRows(of personID: PersistentIdentifier) -> FetchDescriptor<SectionDaySummary> {
        switch self {
        case .days(let days):
            FetchDescriptor(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID && days.contains($0.dayValue)
                })
        case .range(let range):
            FetchDescriptor(predicate: Self.inRange(range, of: personID))
        }
    }

    private static func inRange(
        _ range: Range<Int>, of personID: PersistentIdentifier
    ) -> Predicate<SongDaySummary> {
        let (first, end) = (range.lowerBound, range.upperBound)
        return #Predicate {
            $0.person.persistentModelID == personID && $0.dayValue >= first && $0.dayValue < end
        }
    }

    private static func inRange(
        _ range: Range<Int>, of personID: PersistentIdentifier
    ) -> Predicate<SectionDaySummary> {
        let (first, end) = (range.lowerBound, range.upperBound)
        return #Predicate {
            $0.person.persistentModelID == personID && $0.dayValue >= first && $0.dayValue < end
        }
    }
}

/// The records of the songs some sessions played or reviewed, so a
/// recompute inserts a summary without a fetch for its song; none for
/// sessions read in another context, whose records are that context's.
@MainActor
private struct SongsOfSessions {
    private var records: [SongID: SongRecord] = [:]

    init(_ sessions: [PracticeSession] = []) {
        for session in sessions {
            if let song = session.song { records[song.songID] = song }
            for step in session.orderedSteps {
                if let song = step.reviewedSong { records[song.songID] = song }
            }
        }
    }

    /// `song`'s record: one of the sessions', else `journal`'s in any
    /// state, so a song in the Trash since never stops a session ending.
    mutating func record(of song: SongID, in journal: Journal) throws -> SongRecord {
        if let record = records[song] { return record }
        guard let record = try journal.existingRecord(of: song) else {
            throw Journal.Failure.songUnknown
        }
        records[song] = record
        return record
    }
}
