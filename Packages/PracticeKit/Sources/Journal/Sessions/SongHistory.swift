import Foundation
import PracticeVocabulary
import SwiftData

/// What a person played of one song before a session, as its start reads
/// it from the song's day summaries: no more of the days before than the
/// method's rules ask of them, so the read never grows with the history.
public struct SongHistory: Equatable, Sendable {
    /// Days the whole song held a tempo for clean runs in a row, oldest
    /// first: each of the recent days', the newest ever, and the first at
    /// full speed. Where it was left off, and whether and since when it
    /// held full speed, read alike from these as from every day.
    public let held: [DayTempo]
    /// The cold runs of the whole song that tried it alone, oldest first:
    /// the newest few after the day it first held full speed, enough to
    /// tell how far past full speed it is.
    public let coldRuns: [ColdRunPoint]
    /// The day it was last played, in its own step, and the tempo then.
    public let lastPlayed: DayTempo?

    /// A song held on the days `held`, cold run alone `coldRuns`, last
    /// played as `lastPlayed`.
    public init(held: [DayTempo], coldRuns: [ColdRunPoint], lastPlayed: DayTempo?) {
        self.held = held
        self.coldRuns = coldRuns
        self.lastPlayed = lastPlayed
    }

    /// A song never practiced.
    public static let none = SongHistory(held: [], coldRuns: [], lastPlayed: nil)
}

extension Journal {
    /// What `person` played of `song` before a session starting on the
    /// day `today` falls on, as `calendar` counts it: read from the song's
    /// day summaries, each speed at the song's tempo now
    /// (``SongHistory``), the cold runs that tried it alone up to one
    /// past the `coldRunDaysToPass` that pass it. A song with no tempo
    /// has none, as its runs read as none. A few rows, through the
    /// (person, song, day) index, never a history. Throws
    /// ``Failure/derivedFactsUpdating`` while they are rebuilt.
    public func songHistory(
        of song: SongID, for person: Person, asOf today: Date, coldRunDaysToPass: Int,
        calendar: Calendar = .current
    ) throws -> SongHistory {
        try checkDerivedFactsCurrent(of: person)
        guard let record = try existingRecord(of: song), record.tempo.fullSpeedBPM != nil else {
            return .none
        }
        let rows = SongRows(
            of: person.persistentModelID, onSong: record.persistentModelID,
            in: readingContext())
        let recent = PracticeMethod.recentWindow(endingOn: DayNumber(today, in: calendar))
        let firstAtFullSpeed = try rows.firstHeldAtFullSpeed()
        var held = try rows.held(from: recent?.lowerBound)
        held += [try rows.newestHeld(), firstAtFullSpeed].compactMap(\.self)
        let read = SongDays(tempo: record.tempo, calendar: calendar)
        return SongHistory(
            held: read.held(held),
            coldRuns: try firstAtFullSpeed.map {
                read.coldRuns(
                    try rows.triesAlone(after: $0.dayValue, newest: coldRunDaysToPass + 1))
            } ?? [],
            lastPlayed: try rows.newestPlayed().flatMap(read.lastPlayed))
    }

    /// `line`'s tempo held by `person` on the days before `day` that a
    /// step passing at `passedBPM` on it steps from
    /// (`PracticeProgress.TempoLadder`), at the song's tempo now, oldest
    /// first: each of the recent days ending `day`, which say where it was
    /// left off, and the newest `passesCounted` days held at `passedBPM`
    /// or faster, which are all the ladder counts. A few rows, never a
    /// history. Throws ``Failure/derivedFactsUpdating`` while they are
    /// rebuilt.
    public func earlierDays(
        of line: TempoLine, for person: Person, before day: DayNumber, passedAtBPM passedBPM: Int,
        passesCounted: Int, calendar: Calendar = .current
    ) throws -> [DayTempo] {
        try checkDerivedFactsCurrent(of: person)
        guard let record = try existingRecord(of: line.song), record.tempo.fullSpeedBPM != nil
        else { return [] }
        let rows = LineRows(
            line, of: person.persistentModelID, onSong: record.persistentModelID,
            before: day, in: readingContext())
        let read = SongDays(tempo: record.tempo, calendar: calendar)
        let recent = try PracticeMethod.recentWindow(endingOn: day).map {
            try rows.held(from: $0.lowerBound)
        }
        let passes = try rows.newestHeld(atOrAbove: passedBPM, of: record.tempo, passesCounted)
        return read.held((recent ?? []) + passes)
    }
}

/// A day's speed, a share of full speed, read off its summary.
private struct DaySpeed {
    /// The day, as a ``DayNumber`` raw value.
    let dayValue: Int
    let speed: Double
}

/// A day whose cold run tried the song alone, and whether it was clean.
private struct TriedAlone {
    let day: DaySpeed
    let isClean: Bool
}

/// Day summary rows read as the tempos they keep, at a song's tempo now.
private struct SongDays {
    let tempo: SongTempo
    let calendar: Calendar

    /// `rows`' held tempos, a day once, oldest first.
    func held(_ rows: [DaySpeed]) -> [DayTempo] {
        Dictionary(rows.map { ($0.dayValue, $0.speed) }) { first, _ in first }
            .sorted { $0.key < $1.key }
            .compactMap { day, speed in tempo.bpm(atSpeed: speed).map { tempo(day, $0) } }
    }

    /// `rows`' cold runs, oldest first, each tried alone: the guitar off,
    /// in the band's key.
    func coldRuns(_ rows: [TriedAlone]) -> [ColdRunPoint] {
        rows.sorted { $0.day.dayValue < $1.day.dayValue }.compactMap { row in
            tempo.bpm(atSpeed: row.day.speed).map {
                ColdRunPoint(
                    day: DayNumber(kept: row.day.dayValue).start(in: calendar), bpm: $0,
                    isClean: row.isClean, guitar: .silent)
            }
        }
    }

    /// The day `row` was last played on, and the tempo then.
    func lastPlayed(_ row: DaySpeed) -> DayTempo? {
        tempo.bpm(atSpeed: row.speed).map { tempo(row.dayValue, $0) }
    }

    private func tempo(_ dayValue: Int, _ bpm: Int) -> DayTempo {
        DayTempo(day: DayNumber(kept: dayValue).start(in: calendar), bpm: bpm)
    }
}

/// The fetches of one person's day summaries of one song a session's
/// start reads, each through their (person, song, day) index.
@MainActor
private struct SongRows {
    let person: PersistentIdentifier
    let song: PersistentIdentifier
    let context: ModelContext

    init(
        of person: PersistentIdentifier, onSong song: PersistentIdentifier, in context: ModelContext
    ) {
        self.person = person
        self.song = song
        self.context = context
    }

    /// The days held from `first` on; none without a first.
    func held(from first: DayNumber?) throws -> [DaySpeed] {
        guard let first = first?.rawValue else { return [] }
        let (person, song) = (person, song)
        return try fetch(
            #Predicate {
                $0.person.persistentModelID == person && $0.song.persistentModelID == song
                    && $0.dayValue >= first && $0.heldSpeed != nil
            }
        ).compactMap(Self.held)
    }

    /// The newest day held.
    func newestHeld() throws -> DaySpeed? {
        let (person, song) = (person, song)
        return try fetch(
            #Predicate {
                $0.person.persistentModelID == person && $0.song.persistentModelID == song
                    && $0.heldSpeed != nil
            },
            newestFirst: true, limit: 1
        ).first.flatMap(Self.held)
    }

    /// The first day held at full speed.
    func firstHeldAtFullSpeed() throws -> DaySpeed? {
        let (person, song, full) = (person, song, PracticeMethod.fullSpeed)
        return try fetch(
            #Predicate {
                $0.person.persistentModelID == person && $0.song.persistentModelID == song
                    && $0.heldSpeed.flatMap { $0 >= full } == true
            },
            limit: 1
        ).first.flatMap(Self.held)
    }

    /// The newest `limit` days after `day` whose cold run tried the song
    /// alone (`PlayingAlone`): at full speed or past it, the guitar off,
    /// in the band's key.
    func triesAlone(
        after day: Int, newest limit: Int
    ) throws -> [TriedAlone] {
        let (person, song, full) = (person, song, PracticeMethod.fullSpeed)
        return try fetch(
            #Predicate {
                $0.person.persistentModelID == person && $0.song.persistentModelID == song
                    && $0.dayValue > day && $0.coldRunSpeed.flatMap { $0 >= full } == true
                    && $0.coldRunGuitarOff && !$0.coldRunKeyShifted
            },
            newestFirst: true, limit: limit
        ).compactMap { row in
            row.coldRunSpeed.map {
                TriedAlone(
                    day: DaySpeed(dayValue: row.dayValue, speed: $0), isClean: row.coldRunClean)
            }
        }
    }

    /// The newest day it was played with a speed.
    func newestPlayed() throws -> DaySpeed? {
        let (person, song) = (person, song)
        return try fetch(
            #Predicate {
                $0.person.persistentModelID == person && $0.song.persistentModelID == song
                    && $0.lastSpeed != nil
            },
            newestFirst: true, limit: 1
        ).first.flatMap { row in row.lastSpeed.map { DaySpeed(dayValue: row.dayValue, speed: $0) } }
    }

    private func fetch(
        _ predicate: Predicate<SongDaySummary>, newestFirst: Bool = false, limit: Int? = nil
    ) throws -> [SongDaySummary] {
        var descriptor = FetchDescriptor(
            predicate: predicate,
            sortBy: [SortDescriptor(\.dayValue, order: newestFirst ? .reverse : .forward)])
        descriptor.fetchLimit = limit
        return try context.fetch(descriptor)
    }

    private static func held(_ row: SongDaySummary) -> DaySpeed? {
        row.heldSpeed.map { DaySpeed(dayValue: row.dayValue, speed: $0) }
    }
}

/// The fetches of one person's day summaries of one tempo line, the whole
/// song's or a section's, before a day, that a step's tempo ladder reads,
/// each through their (person, song, day) index.
@MainActor
private struct LineRows {
    let section: UUID?
    let person: PersistentIdentifier
    let song: PersistentIdentifier
    let before: Int
    let context: ModelContext

    init(
        _ line: TempoLine, of person: PersistentIdentifier, onSong song: PersistentIdentifier,
        before day: DayNumber, in context: ModelContext
    ) {
        section = line.sectionID?.uuid
        self.person = person
        self.song = song
        before = day.rawValue
        self.context = context
    }

    /// The days held from `first` on.
    func held(from first: DayNumber) throws -> [DaySpeed] {
        try held(from: first.rawValue, atOrAbove: nil, limit: nil)
    }

    /// The newest `limit` days whose tempo held reads as `bpm` or faster
    /// at `tempo`. The store compares speeds, so it fetches from just
    /// under the slowest that does, and the tempo decides; should one
    /// fetched read slower, as a tempo corrected since can make a speed
    /// fall on the line between two tempos, every such day is read.
    func newestHeld(
        atOrAbove bpm: Int, of tempo: SongTempo, _ limit: Int
    ) throws -> [DaySpeed] {
        guard limit > 0, let full = tempo.fullSpeedBPM else { return [] }
        let slowest =
            bpm >= full ? PracticeMethod.fullSpeed : (Double(bpm) - 0.5) / Double(full) - 1e-9
        let reads = { (held: DaySpeed) in (tempo.bpm(atSpeed: held.speed) ?? 0) >= bpm }
        let newest = try held(from: nil, atOrAbove: slowest, limit: limit)
        guard !newest.allSatisfy(reads) else { return newest }
        return Array(
            try held(from: nil, atOrAbove: slowest, limit: nil).filter(reads).prefix(limit))
    }

    /// The days held from `first` on (any, when nil), at `slowest` or
    /// faster (any, when nil: a held speed is above none), newest first,
    /// `limit` at most.
    private func held(
        from first: Int?, atOrAbove slowest: Double?, limit: Int?
    ) throws -> [DaySpeed] {
        let (person, song, before) = (person, song, before)
        let (first, slowest) = (first ?? .min, slowest ?? 0)
        guard let section else {
            var descriptor = FetchDescriptor<SongDaySummary>(
                predicate: #Predicate {
                    $0.person.persistentModelID == person && $0.song.persistentModelID == song
                        && $0.dayValue >= first && $0.dayValue < before
                        && $0.heldSpeed.flatMap { $0 >= slowest } == true
                },
                sortBy: [SortDescriptor(\.dayValue, order: .reverse)])
            descriptor.fetchLimit = limit
            return try context.fetch(descriptor).compactMap { row in
                row.heldSpeed.map { DaySpeed(dayValue: row.dayValue, speed: $0) }
            }
        }
        var descriptor = FetchDescriptor<SectionDaySummary>(
            predicate: #Predicate {
                $0.person.persistentModelID == person && $0.song.persistentModelID == song
                    && $0.sectionID == section && $0.dayValue >= first && $0.dayValue < before
                    && $0.heldSpeed.flatMap { $0 >= slowest } == true
            },
            sortBy: [SortDescriptor(\.dayValue, order: .reverse)])
        descriptor.fetchLimit = limit
        return try context.fetch(descriptor).compactMap { row in
            row.heldSpeed.map { DaySpeed(dayValue: row.dayValue, speed: $0) }
        }
    }
}
