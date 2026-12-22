import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// The status of every song `person` has placed.
    public func statuses(for person: Person) throws -> [SongID: SongProgress.Status] {
        Dictionary(
            try progress(of: person).map { ($0.songID, $0.status) },
            uniquingKeysWith: { first, _ in first })
    }

    /// When each song `person` has placed reached its status: for
    /// "Mastered November 20".
    public func statusDates(for person: Person) throws -> [SongID: Date] {
        Dictionary(
            try progress(of: person).map { ($0.songID, $0.changedAt) },
            uniquingKeysWith: { first, _ in first })
    }

    /// When each song `person` can play came into Can play: from outside
    /// it, the latest time; moved within it, when it first came.
    public func canPlayDates(for person: Person) throws -> [SongID: Date] {
        Dictionary(
            try progress(of: person).filter(\.status.canPlay).map {
                ($0.songID, $0.cameIntoCanPlayAt ?? $0.changedAt)
            },
            uniquingKeysWith: { first, _ in first })
    }

    /// When `song` came into Can play for `person`, as
    /// ``canPlayDates(for:)`` has it; nil when it can't play, or isn't
    /// known. One row, by its two links, where a session's start needs
    /// one song's.
    public func canPlayDate(of song: SongID, for person: Person) throws -> Date? {
        guard let recordID = try existingRecord(of: song)?.persistentModelID else { return nil }
        let personID = person.persistentModelID
        var descriptor = FetchDescriptor<SongProgress>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.song.persistentModelID == recordID
            })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first.flatMap {
            $0.status.canPlay ? ($0.cameIntoCanPlayAt ?? $0.changedAt) : nil
        }
    }

    /// Every song `person` has placed, through the person's own link,
    /// each row's song read in the same fetch: a song's identity is on
    /// its record, which would otherwise be faulted row by row.
    private func progress(of person: Person) throws -> [SongProgress] {
        let personID = person.persistentModelID
        var descriptor = FetchDescriptor<SongProgress>(
            predicate: #Predicate { $0.person.persistentModelID == personID })
        descriptor.relationshipKeyPathsForPrefetching = [\.song]
        return try context.fetch(descriptor)
    }

    /// Moves `song` to `status` for `person`, keeping when it first
    /// reached Can play; into Can play from outside it, notes when it came
    /// (``canPlayDates(for:)``). Moved within Can play, a song there since
    /// before that was kept keeps the date it had: its last change.
    public func setStatus(
        _ status: SongProgress.Status, of song: SongID, for person: Person, at date: Date = .now
    ) throws {
        try write { try changeStatus(status, of: song, for: person, at: date) }
    }

    /// ``setStatus(_:of:for:at:)``'s change, within a write, which says
    /// so once saved (``onSongStatusChange``).
    func changeStatus(
        _ status: SongProgress.Status, of song: SongID, for person: Person, at date: Date = .now
    ) throws {
        changesAStatus = true
        let record = try record(of: song)
        let personID = person.persistentModelID
        let recordID = record.persistentModelID
        var descriptor = FetchDescriptor<SongProgress>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.song.persistentModelID == recordID
            })
        descriptor.fetchLimit = 1
        guard let progress = try context.fetch(descriptor).first else {
            return context.insert(
                SongProgress(person: person, song: record, status: status, at: date))
        }
        let couldPlay = progress.status.canPlay
        if status.canPlay, couldPlay {
            progress.cameIntoCanPlayAt = progress.cameIntoCanPlayAt ?? progress.changedAt
        } else if status.canPlay {
            progress.cameIntoCanPlayAt = date
        }
        progress.statusValue = status.rawValue
        progress.changedAt = date
        if status.canPlay, progress.canPlaySince == nil { progress.canPlaySince = date }
    }

    /// Records `seconds` of `person` playing `song` outside a session (nil
    /// for free play on Play, with no song). Returns the record, or nil for
    /// under a second, which is not kept.
    @discardableResult
    public func recordPlay(
        of song: SongID?, for person: Person, from start: Date, seconds: Double
    ) throws -> PlayTime? {
        return try write {
            guard seconds >= 1 else { return nil }
            let play = PlayTime(
                person: person, song: try song.map(record(of:)), startedAt: start,
                seconds: seconds)
            context.insert(play)
            return play
        }
    }

    /// Counts `play` as practice (docs/design.md, *Play*: "Count this as
    /// practice"): its time joins the day's practice, makes the day a
    /// practice day for the streak, and is a song's practice, not its
    /// playing.
    public func countAsPractice(_ play: PlayTime) throws {
        try write {
            play.countsAsPractice = true
        }
    }

    /// The seconds `person` counted as practice from playing in
    /// `interval`, by the day each play began in `calendar`.
    public func countedPlaySeconds(
        for person: Person, in interval: DateInterval, calendar: Calendar = .current
    ) throws -> [Date: Double] {
        try countedPlays(for: person, in: interval).reduce(into: [:]) { days, play in
            days[calendar.startOfDay(for: play.startedAt), default: 0] += play.seconds
        }
    }

    /// `person`'s plays in `interval` that they counted as practice.
    func countedPlays(for person: Person, in interval: DateInterval) throws -> [PlayTime] {
        try context.fetch(Self.countedPlaysWanted(of: person, in: interval))
    }

    /// The fetch of `person`'s plays in `interval` that they counted as
    /// practice, oldest first, in whichever context reads.
    static func countedPlaysWanted(
        of person: Person, in interval: DateInterval
    ) -> FetchDescriptor<PlayTime> {
        let (start, end, personID) = (interval.start, interval.end, person.persistentModelID)
        return FetchDescriptor<PlayTime>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.countsAsPractice
                    && $0.startedAt >= start && $0.startedAt < end
            },
            sortBy: [SortDescriptor(\.startedAt)])
    }

    /// Of `songs`, the one `person` spent time with last: in a finished
    /// session, or played outside one; nil with none. For "Continue
    /// Harbor Road" with no song chosen. Reads their latest session and
    /// their latest play of one of `songs`, a row each.
    public func songPracticedLast(for person: Person, among songs: Set<SongID>) throws -> SongID? {
        guard !songs.isEmpty else { return nil }
        let player = person.persistentModelID
        let records = try records(of: songs)
        var session = FetchDescriptor<PracticeSession>(
            predicate: #Predicate {
                $0.person.persistentModelID == player && $0.endedAt != nil
                    && $0.song.flatMap { records.contains($0.persistentModelID) } == true
            },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        session.fetchLimit = 1
        var play = FetchDescriptor<PlayTime>(
            predicate: #Predicate {
                $0.person.persistentModelID == player
                    && $0.song.flatMap { records.contains($0.persistentModelID) } == true
            },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        play.fetchLimit = 1
        let latest =
            try context.fetch(session).map { (song: $0.songID, at: $0.startedAt) }
            + context.fetch(play).map { (song: $0.songID, at: $0.startedAt) }
        return latest.max { $0.at < $1.at }?.song
    }

    /// The time `person` has spent on `song`, and how often they came back
    /// to it once they could play it: their finished sessions on it and
    /// their plays of it, read as a long read a slice at a time, with
    /// `between` after each slice (by default the main actor runs anything
    /// else there). Throws `CancellationError` once its task is cancelled
    /// or their removal begins.
    public func time(
        on song: SongID, for person: Person,
        between: () async throws -> Void = { await Task.yield() }
    ) async throws -> SongTime {
        guard let record = try existingRecord(of: song) else { return SongTime() }
        let (personID, recordID) = (person.persistentModelID, record.persistentModelID)
        return try await readAtLength(of: person) { read in
            let reading = SongTimeReading(of: personID, on: recordID, in: container)
            let since = SongTime(canPlaySince: try reading.canPlaySince())
            let practiced = try await since.adding(
                slicesOf: reading.sessions(after:), read: read, between: between)
            try await between()
            try read.checkCancellation()
            return try await practiced.adding(
                slicesOf: reading.plays(after:), read: read, between: between)
        }
    }
}

/// The fetches of one long read of a person's time with a song, each
/// sought by the person and when each row began, the song tested beside
/// (the Journal guide, *Comparing an optional link*), in a context of its
/// own that never saves.
struct SongTimeReading {
    /// The sessions a slice reads, as values.
    static let sessionsASlice = 300
    /// The plays a slice reads, as values.
    static let playsASlice = 1_000

    private let person: PersistentIdentifier
    private let song: PersistentIdentifier
    private let reading: ModelContext

    /// The reads of `person`'s time with `song`, the record's id.
    init(
        of person: PersistentIdentifier, on song: PersistentIdentifier, in container: ModelContainer
    ) {
        self.person = person
        self.song = song
        reading = ModelContext(container)
        reading.autosaveEnabled = false
    }

    /// When the song first reached Can play for the person, from their
    /// one progress row for it.
    func canPlaySince() throws -> Date? {
        let (personID, songID) = (person, song)
        var descriptor = FetchDescriptor<SongProgress>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.song.persistentModelID == songID
            })
        descriptor.fetchLimit = 1
        return try reading.fetch(descriptor).first?.canPlaySince
    }

    /// The next slice past `cursor` of the person's finished sessions on
    /// the song, oldest first.
    func sessions(after cursor: PageCursor<UUID>) throws -> TimeSlice {
        let (personID, songID, after, readAtIt) = (person, song, cursor.edge, cursor.readAtIt)
        let sought = #Predicate<PracticeSession> {
            $0.person.persistentModelID == personID && $0.startedAt >= after
        }
        let beside = #Predicate<PracticeSession> {
            $0.endedAt != nil && !readAtIt.contains($0.id)
                && $0.song?.persistentModelID == songID
        }
        var descriptor = FetchDescriptor<PracticeSession>(
            predicate: #Predicate { sought.evaluate($0) && beside.evaluate($0) },
            sortBy: [SortDescriptor(\.startedAt)])
        descriptor.fetchLimit = Self.sessionsASlice
        let sessions = try reading.fetch(descriptor)
        return TimeSlice(
            spent: sessions.map {
                TimeSpent(id: $0.id, startedAt: $0.startedAt, practice: $0.practicedSeconds ?? 0)
            },
            isFull: sessions.count == Self.sessionsASlice)
    }

    /// The next slice past `cursor` of the person's plays of the song,
    /// oldest first.
    func plays(after cursor: PageCursor<UUID>) throws -> TimeSlice {
        let (personID, songID, after, readAtIt) = (person, song, cursor.edge, cursor.readAtIt)
        let sought = #Predicate<PlayTime> {
            $0.person.persistentModelID == personID && $0.startedAt >= after
        }
        let beside = #Predicate<PlayTime> {
            !readAtIt.contains($0.id) && $0.song?.persistentModelID == songID
        }
        var descriptor = FetchDescriptor<PlayTime>(
            predicate: #Predicate { sought.evaluate($0) && beside.evaluate($0) },
            sortBy: [SortDescriptor(\.startedAt)])
        descriptor.fetchLimit = Self.playsASlice
        let plays = try reading.fetch(descriptor)
        return TimeSlice(spent: plays.map(TimeSpent.init), isFull: plays.count == Self.playsASlice)
    }
}

/// A slice of a long read of time with a song: what it read, and whether
/// it was full, so more may follow.
struct TimeSlice {
    let spent: [TimeSpent]
    let isFull: Bool
}

extension SongTime {
    /// The time with every slice `fetch` reads added, oldest first, with
    /// `between` after each full slice.
    @MainActor
    fileprivate func adding(
        slicesOf fetch: (PageCursor<UUID>) throws -> TimeSlice, read: LongRead,
        between: () async throws -> Void
    ) async throws -> SongTime {
        var (time, cursor) = (self, PageCursor<UUID>(from: .distantPast))
        while true {
            let slice = try fetch(cursor)
            time = slice.spent.reduce(time) { $0.adding($1) }
            guard slice.isFull else { return time }
            cursor.move(past: slice.spent.map { ($0.id, $0.startedAt) })
            try await between()
            try read.checkCancellation()
        }
    }
}
