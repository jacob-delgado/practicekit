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
    /// How many of a song's sessions a page of ``heldTempo(ofSong:for:days:inARow:calendar:)``
    /// reads: its latest session usually holds a tempo.
    private static let heldTempoPage = 5

    /// The day `person` last held `song` for `inARow` clean runs in a row
    /// of the whole song, in the recent days ending with `date`'s
    /// (``PracticeVocabulary/PracticeMethod/recentWindow(endingOn:)``), and
    /// the tempo held then (``heldTempo(ofSong:for:days:inARow:calendar:)``);
    /// nil if it wasn't.
    public func heldTempo(
        ofSong song: SongID, for person: Person, asOf date: Date, inARow: Int,
        calendar: Calendar = .current
    ) throws -> DayTempo? {
        guard let recent = PracticeMethod.recentWindow(endingOn: DayNumber(date, in: calendar))
        else { return nil }
        return try heldTempo(
            ofSong: song, for: person, days: recent, inARow: inARow, calendar: calendar)
    }

    /// The day `person` last held `song` for `inARow` clean runs in a row
    /// of the whole song, among its sessions that count for `days`, and
    /// the tempo held then, the day starting where `calendar` starts it,
    /// as ``heldTempoLines(for:in:inARow:calendar:)`` reads it; nil if it
    /// wasn't. Reads the song's sessions newest first, a few at a time,
    /// and stops once that day is whole: a session begun earlier can't
    /// count for a day past its start's in the eastmost time zone.
    public func heldTempo(
        ofSong song: SongID, for person: Person, days: ClosedRange<DayNumber>, inARow: Int,
        calendar: Calendar = .current
    ) throws -> DayTempo? {
        guard let recordID = try existingRecord(of: song)?.persistentModelID else { return nil }
        let wanted = SessionsWanted(
            of: person, onSong: recordID, days: DayNumber.rawValues(of: days))
        var lines = HeldTempoLines.Builder()
        try readNewestFirst(
            Self.heldTempoPage, at: \.startedAt, fetch: wanted.newestFirst
        ) { page in
            for session in page {
                Self.hold(session, in: &lines, inARow: inARow)
            }
            guard let oldest = page.last?.startedAt, let held = lines.latestDayHeld(ofSong: song)
            else { return .goOn }
            return Self.latestDay(ofRowBegunAt: oldest) < held ? .stop : .goOn
        }
        guard let day = lines.latestDayHeld(ofSong: song), let bpm = lines.latestHeld(ofSong: song)
        else { return nil }
        return DayTempo(day: day.start(in: calendar), bpm: bpm)
    }
}

/// What a person played of one song in its recent days, as Today reads
/// the chosen song: each session's facts, copied once for every fold, the
/// lines they held, and what reads them.
public struct RecentSongPractice: Equatable, Sendable {
    /// Each of its finished sessions' facts, oldest first.
    public let sessions: [SessionFacts]
    /// The tempos it held for clean runs in a row: the whole song's line
    /// and each of its sections'.
    public let lines: HeldTempoLines
    /// The song's tempo now, which the facts' speeds read against; nil
    /// for a song the journal doesn't know.
    public let tempo: SongTempo?
    /// Its sections' names now, retired ones too, by identity.
    public let sectionNames: [SectionID: String]
    /// The day it was last played, in its own step, and the tempo then.
    public let lastPlayed: DayTempo?
}

extension Journal {
    /// What `person` played of `song` on `days`, held for `inARow` clean
    /// runs in a row: its own finished sessions that count for them, with
    /// their steps and reps in two fetches, in a context of its own that
    /// never saves, each copied once into facts that its lines and its
    /// momentum both read, each day starting where `calendar` starts it.
    /// Its sections are named as the song names them now, from the song's
    /// few sections, never from every rep.
    public func recentPractice(
        ofSong song: SongID, for person: Person, days: ClosedRange<DayNumber>, inARow: Int,
        calendar: Calendar = .current
    ) throws -> RecentSongPractice {
        guard let record = try existingRecord(of: song) else {
            return RecentSongPractice(
                sessions: [], lines: HeldTempoLines(songs: [:], sections: [:]), tempo: nil,
                sectionNames: [:], lastPlayed: nil)
        }
        let reading = readingContext()
        let wanted = SessionsWanted(
            of: person, onSong: record.persistentModelID, days: DayNumber.rawValues(of: days))
        let sessions = try Self.withReps(wanted.oldestFirst(), in: reading)
        let facts = sessions.map { SessionFacts($0, song: song) }
        let (tempo, names) = (record.tempo, record.sectionNames)
        var lines = HeldTempoLines.Builder()
        for session in facts {
            Self.hold(session, at: tempo, sectionNames: { names }, in: &lines, inARow: inARow)
        }
        return RecentSongPractice(
            sessions: facts, lines: lines.lines(in: calendar), tempo: tempo,
            sectionNames: names,
            lastPlayed: .lastPlayed(in: sessions, calendar: calendar))
    }
}

extension DayTempo {
    /// The day the latest of `sessions`, oldest first, played its song in
    /// its own step at a known tempo, and that tempo; nil with none.
    static func lastPlayed(in sessions: [PracticeSession], calendar: Calendar) -> DayTempo? {
        for session in sessions.reversed() {
            if let bpm = session.songTempoBPM {
                return DayTempo(day: session.day.start(in: calendar), bpm: bpm)
            }
        }
        return nil
    }
}
