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

    /// Every song `person` has placed, through the person's own link.
    private func progress(of person: Person) throws -> [SongProgress] {
        let personID = person.persistentModelID
        return try context.fetch(
            FetchDescriptor<SongProgress>(
                predicate: #Predicate { $0.person.persistentModelID == personID }))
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

    /// ``setStatus(_:of:for:at:)``'s change, within a write.
    func changeStatus(
        _ status: SongProgress.Status, of song: SongID, for person: Person, at date: Date = .now
    ) throws {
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
        let start = interval.start
        let end = interval.end
        let personID = person.persistentModelID
        return try context.fetch(
            FetchDescriptor<PlayTime>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID && $0.countsAsPractice
                        && $0.startedAt >= start && $0.startedAt < end
                },
                sortBy: [SortDescriptor(\.startedAt)]))
    }

    /// The best clean run's share of full speed on `song`, of anyone's
    /// runs of it; nil with none.
    public func bestCleanSpeed(ofSong song: SongID) throws -> Double? {
        try steps(playing: song).flatMap { $0.reps ?? [] }.filter(\.isClean).compactMap(\.songSpeed)
            .max()
    }

    /// How many tempos a correction of `song` changes as they read: its
    /// runs with a speed, and the tempo goals on it or one of its parts,
    /// retired ones too.
    public func tempoValuesMoved(bySong song: SongID) throws -> Int {
        let runs = try steps(playing: song).flatMap { $0.reps ?? [] }
        return runs.count { $0.songSpeed != nil } + (try tempoGoalCount(on: song))
    }

    /// The steps of anyone's sessions that played `song`: those on the
    /// song of a session on it, and reviews of it in any session.
    private func steps(playing song: SongID) throws -> [SessionStep] {
        guard let recordID = try existingRecord(of: song)?.persistentModelID else { return [] }
        let sessions = try sessions(on: song)
        let reviews = try context.fetch(
            FetchDescriptor<SessionStep>(
                predicate: #Predicate { $0.reviewedSong?.persistentModelID == recordID }))
        return sessions.flatMap(\.orderedSteps).filter(\.playsTheSessionsSong) + reviews
    }

    /// How many of anyone's tempo goals are kept as a speed on `song` or
    /// one of its parts, retired parts included: counted through each
    /// goal's own item links, so only the song's goals are read.
    private func tempoGoalCount(on song: SongID) throws -> Int {
        guard let recordID = try existingRecord(of: song)?.persistentModelID else { return 0 }
        let sections = try context.fetchIdentifiers(
            FetchDescriptor<SectionRecord>(
                predicate: #Predicate { $0.song.persistentModelID == recordID }))
        return try context.fetchCount(
            FetchDescriptor<Goal>(
                predicate: #Predicate {
                    $0.targetSpeed != nil
                        && ($0.itemSong?.persistentModelID == recordID
                            || $0.itemSection.flatMap { sections.contains($0.persistentModelID) }
                                == true)
                }))
    }

    /// The sessions of anyone on `song`.
    private func sessions(on song: SongID) throws -> [PracticeSession] {
        guard let recordID = try existingRecord(of: song)?.persistentModelID else { return [] }
        return try context.fetch(
            FetchDescriptor<PracticeSession>(
                predicate: #Predicate { $0.song?.persistentModelID == recordID }))
    }

    /// How many of a person's sessions, or plays, a page of
    /// ``songPracticedLast(for:among:)`` reads.
    private static let lastTimePage = 20

    /// Of `songs`, the one `person` spent time with last: in a finished
    /// session, or played outside one; nil with none. For "Continue
    /// Harbor Road" with no song chosen. Reads their sessions and plays
    /// newest first, a page at a time, until one is of `songs`.
    public func songPracticedLast(for person: Person, among songs: Set<SongID>) throws -> SongID? {
        guard !songs.isEmpty else { return nil }
        let player = person.persistentModelID
        let session = try latest(
            FetchDescriptor<PracticeSession>(
                predicate: #Predicate {
                    $0.person.persistentModelID == player && $0.endedAt != nil
                },
                sortBy: [SortDescriptor(\.startedAt, order: .reverse)]),
            among: songs
        ) { ($0.songID, $0.startedAt) }
        let play = try latest(
            FetchDescriptor<PlayTime>(
                predicate: #Predicate { $0.person.persistentModelID == player && $0.song != nil },
                sortBy: [SortDescriptor(\.startedAt, order: .reverse)]),
            among: songs
        ) { ($0.songID, $0.startedAt) }
        return [session, play].compactMap { $0 }.max { $0.at < $1.at }?.song
    }

    /// The first row `descriptor` fetches, newest first, whose song is
    /// one of `songs`, a page at a time: its song and when.
    private func latest<Row: PersistentModel>(
        _ descriptor: FetchDescriptor<Row>, among songs: Set<SongID>,
        played: (Row) -> (SongID?, Date)
    ) throws -> (song: SongID, at: Date)? {
        var descriptor = descriptor
        descriptor.fetchLimit = Self.lastTimePage
        while true {
            let page = try context.fetch(descriptor)
            for row in page {
                let (song, at) = played(row)
                if let song, songs.contains(song) { return (song, at) }
            }
            guard page.count == Self.lastTimePage else { return nil }
            descriptor.fetchOffset = (descriptor.fetchOffset ?? 0) + page.count
        }
    }

    /// The time `person` has spent on `song`, and how often they came back
    /// to it once they could play it.
    public func time(on song: SongID, for person: Person) throws -> SongTime {
        guard let record = try existingRecord(of: song) else {
            return SongTime(practiceSeconds: 0, playingSeconds: 0, revisits: 0)
        }
        let personID = person.id
        let sessions = try sessions(on: song).filter {
            $0.endedAt != nil && $0.person.id == personID
        }
        let (player, recordID) = (person.persistentModelID, record.persistentModelID)
        let plays = try context.fetch(
            FetchDescriptor<PlayTime>(
                predicate: #Predicate {
                    $0.person.persistentModelID == player
                        && $0.song?.persistentModelID == recordID
                }))
        let since = try progress(of: person).first { $0.songID == song }?.canPlaySince
        let revisits =
            since.map { since in
                sessions.filter { $0.startedAt > since }.count
                    + plays.filter { $0.startedAt > since }.count
            } ?? 0
        let counted = plays.filter(\.countsAsPractice)
        return SongTime(
            practiceSeconds: sessions.compactMap(\.practicedSeconds).reduce(0, +)
                + counted.map(\.seconds).reduce(0, +),
            playingSeconds: plays.filter { !$0.countsAsPractice }.map(\.seconds).reduce(0, +),
            revisits: revisits)
    }
}
