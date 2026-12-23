import Foundation
import PracticeVocabulary
import SwiftData

/// A song practiced lately, and the day it was last played then and the
/// tempo.
public struct RecentSong: Equatable, Sendable {
    /// The song.
    public let song: SongID
    /// The day it was last played in its own step, among the sessions
    /// read, and the tempo then (``PracticeSession/songTempoBPM``); nil
    /// with none at a known tempo.
    public let lastPlayed: DayTempo?

    /// `song`, last played as `lastPlayed`.
    public init(song: SongID, lastPlayed: DayTempo?) {
        self.song = song
        self.lastPlayed = lastPlayed
    }
}

extension Journal {
    /// How many of a person's latest sessions say what they practiced
    /// lately: about two months of daily practice.
    public static let recentSessionCount = 50

    /// The songs of `person`'s latest `count` finished sessions begun
    /// before `date`, the most recent first, each once, with the day each
    /// was last played among them, as `calendar` counts days, and the
    /// tempo: what Today's reviews play through, and where each was left
    /// off when no tempo was held lately. Bounded by the sessions read,
    /// never the person's whole history; a session's reps are read only
    /// while its song's tempo is unknown.
    public func recentSongs(
        of person: Person, before date: Date, sessions count: Int = recentSessionCount,
        calendar: Calendar = .current
    ) throws -> [RecentSong] {
        let personID = person.persistentModelID
        var descriptor = FetchDescriptor<PracticeSession>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.startedAt < date
                    && $0.endedAt != nil
            },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        descriptor.fetchLimit = count
        var songs: [SongID] = []
        var played: [SongID: DayTempo] = [:]
        let sessions = try context.fetch(descriptor)
        var byRecord = SongsByRecord()
        try byRecord.read(sessions.compactMap { $0.song?.persistentModelID }, in: context)
        for session in sessions {
            guard let song = byRecord[session.song]?.id else { continue }
            if !songs.contains(song) { songs.append(song) }
            if played[song] == nil, let bpm = session.songTempoBPM {
                played[song] = DayTempo(day: session.day.start(in: calendar), bpm: bpm)
            }
        }
        return songs.map { RecentSong(song: $0, lastPlayed: played[$0]) }
    }
}

extension Journal {
    /// The day `person` last held `song` for clean runs in a row of the
    /// whole song, from `first` on (ever, when nil), and the tempo held
    /// then, at the song's tempo now, the day starting where `calendar`
    /// starts it; nil if it wasn't. One summary row, newest by its day:
    /// a day after today's, a session begun west of the date line, counts
    /// as any other. Throws ``Failure/derivedFactsUpdating`` while the
    /// summaries are rebuilt.
    public func heldTempo(
        ofSong song: SongID, for person: Person, from first: DayNumber?,
        calendar: Calendar = .current
    ) throws -> DayTempo? {
        try checkDerivedFactsCurrent(of: person)
        guard let record = try existingRecord(of: song) else { return nil }
        let (personID, recordID) = (person.persistentModelID, record.persistentModelID)
        let firstDay = first?.rawValue ?? .min
        var newest = FetchDescriptor<SongDaySummary>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.song.persistentModelID == recordID
                    && $0.dayValue >= firstDay && $0.heldSpeed != nil
            },
            sortBy: [SortDescriptor(\.dayValue, order: .reverse)])
        newest.fetchLimit = 1
        guard let row = try readingContext().fetch(newest).first,
            let speed = row.heldSpeed, let bpm = record.tempo.bpm(atSpeed: speed)
        else { return nil }
        return DayTempo(day: DayNumber(kept: row.dayValue).start(in: calendar), bpm: bpm)
    }
}

/// What a person played of one song in its recent days, as Today reads
/// the chosen song from its day summaries: each day's facts, the lines
/// they held, and what reads them.
public struct RecentSongPractice: Equatable, Sendable {
    /// Its days as their summaries keep them: each it was practiced or
    /// run through, and each of its sections' days.
    public let days: DaySummaries
    /// The tempos it held for clean runs in a row: the whole song's line
    /// and each of its sections'.
    public let lines: HeldTempoLines
    /// The song's tempo now, which the days' speeds read against; nil
    /// for a song the journal doesn't know.
    public let tempo: SongTempo?
    /// Its sections' names now, retired ones too, by identity.
    public let sectionNames: [SectionID: String]
    /// The day it was last played, in its own step, and the tempo then.
    public let lastPlayed: DayTempo?

    /// A song the journal doesn't know: no days.
    static let none = RecentSongPractice(
        days: DaySummaries(), lines: HeldTempoLines(songs: [:], sections: [:]), tempo: nil,
        sectionNames: [:], lastPlayed: nil)
}

extension Journal {
    /// What `person` played of `song` from `first` on, as its day
    /// summaries keep it, each day starting where `calendar` starts it:
    /// a day after today's, a session begun west of the date line,
    /// counts as any other. Its lines and where it was last played read
    /// at its tempo now, its sections named as the song names them now.
    /// A few rows a day, through the (person, song, day) index, in a
    /// context of its own that never saves. Throws
    /// ``Failure/derivedFactsUpdating`` while they are rebuilt.
    public func recentPractice(
        ofSong song: SongID, for person: Person, from first: DayNumber,
        calendar: Calendar = .current
    ) throws -> RecentSongPractice {
        try checkDerivedFactsCurrent(of: person)
        guard let record = try existingRecord(of: song) else { return .none }
        let (personID, recordID) = (person.persistentModelID, record.persistentModelID)
        let firstDay = first.rawValue
        let reading = readingContext()
        let songRows = try reading.fetch(
            FetchDescriptor<SongDaySummary>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID
                        && $0.song.persistentModelID == recordID && $0.dayValue >= firstDay
                }))
        let sectionRows = try reading.fetch(
            FetchDescriptor<SectionDaySummary>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID
                        && $0.song.persistentModelID == recordID && $0.dayValue >= firstDay
                }))
        let days = Self.daySummaries(kept: songRows, sectionRows)
        let (tempo, names) = (record.tempo, record.sectionNames)
        var lines = HeldTempoLines.Builder()
        lines.add(days, at: { _ in tempo }, sectionNames: { _ in names })
        return RecentSongPractice(
            days: days, lines: lines.lines(in: calendar), tempo: tempo, sectionNames: names,
            lastPlayed: days.lastPlayed(ofSong: song, at: tempo, calendar: calendar))
    }
}

extension HeldTempoLines.Builder {
    /// Adds the tempos `summaries` keep: each day's held for clean runs
    /// in a row and its fastest clean run alone, of each song and each
    /// of its sections, read at its song's tempo by `tempo`, a section
    /// named by its song's `sectionNames`, asked once a section is met.
    mutating func add(
        _ summaries: DaySummaries, at tempo: (SongID) -> SongTempo?,
        sectionNames: (SongID) -> [SectionID: String]
    ) {
        for (key, facts) in summaries.songs {
            guard let songTempo = tempo(key.song) else { continue }
            add(
                songTempo.bpm(held: facts.heldSpeed, fastest: facts.fastestSpeed), on: key.day,
                over: .wholeSong, of: key.song)
        }
        var names: [SongID: [SectionID: String]] = [:]
        for (key, facts) in summaries.sections {
            guard let songTempo = tempo(key.song) else { continue }
            if names[key.song] == nil { names[key.song] = sectionNames(key.song) }
            let name = names[key.song]?[key.section] ?? ""
            add(
                songTempo.bpm(held: facts.heldSpeed, fastest: facts.fastestSpeed), on: key.day,
                over: .section(id: key.section, name: name), of: key.song)
        }
    }

    /// Adds a day's tempo `held` and its `fastest` clean run alone over
    /// `coverage` of `song`.
    private mutating func add(
        _ bpm: (held: Int?, fastest: Int?), on day: DayNumber, over coverage: RepCoverage,
        of song: SongID
    ) {
        if let held = bpm.held { hold(held, on: day, over: coverage, of: song) }
        if let fastest = bpm.fastest { play(fastest, on: day, over: coverage, of: song) }
    }
}

extension SongTempo {
    /// The tempos of a day's `held` speed and its `fastest`, each nil
    /// with no speed.
    fileprivate func bpm(held: Double?, fastest: Double?) -> (held: Int?, fastest: Int?) {
        (held.flatMap(bpm(atSpeed:)), fastest.flatMap(bpm(atSpeed:)))
    }
}

extension DaySummaries {
    /// The newest day `song` was played among these, in its own step at
    /// a known tempo, read at `tempo`, and that tempo; nil with none.
    func lastPlayed(ofSong song: SongID, at tempo: SongTempo, calendar: Calendar) -> DayTempo? {
        songs.filter { $0.key.song == song && $0.value.lastSpeed != nil }
            .max { $0.key.day < $1.key.day }
            .flatMap { key, facts in
                facts.lastSpeed.flatMap(tempo.bpm(atSpeed:)).map {
                    DayTempo(day: key.day.start(in: calendar), bpm: $0)
                }
            }
    }
}
