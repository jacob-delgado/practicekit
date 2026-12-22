import Foundation
import PracticeVocabulary
import SwiftData

/// A song practiced lately, and the tempo it was last played at then.
public struct RecentSong: Equatable, Sendable {
    /// The song.
    public let song: SongID
    /// The tempo it was last played at in its own step, among the
    /// sessions read (``PracticeSession/songTempoBPM``); nil with none at
    /// a known tempo.
    public let lastTempoBPM: Int?

    /// `song`, last played at `lastTempoBPM`.
    public init(song: SongID, lastTempoBPM: Int?) {
        self.song = song
        self.lastTempoBPM = lastTempoBPM
    }
}

extension Journal {
    /// How many of a person's latest sessions say what they practiced
    /// lately: about two months of daily practice.
    public static let recentSessionCount = 50

    /// The songs of `person`'s latest `count` finished sessions begun
    /// before `date`, the most recent first, each once, with the tempo
    /// each was last played at among them: what Today's reviews play
    /// through, and where each was left off when no tempo was held.
    /// Bounded by the sessions read, never the person's whole history;
    /// a session's reps are read only while its song's tempo is unknown.
    public func recentSongs(
        of person: Person, before date: Date, sessions count: Int = recentSessionCount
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
        var tempos: [SongID: Int] = [:]
        let sessions = try context.fetch(descriptor)
        var byRecord = SongsByRecord()
        try byRecord.read(sessions.compactMap { $0.song?.persistentModelID }, in: context)
        for session in sessions {
            guard let song = byRecord[session.song]?.id else { continue }
            if !songs.contains(song) { songs.append(song) }
            if tempos[song] == nil, let bpm = session.songTempoBPM { tempos[song] = bpm }
        }
        return songs.map { RecentSong(song: $0, lastTempoBPM: tempos[$0]) }
    }
}

extension Journal {
    /// How many of a song's sessions a page of ``heldTempo(ofSong:for:before:inARow:calendar:)``
    /// reads: its latest session usually holds a tempo.
    private static let heldTempoPage = 5

    /// The day `person` last held `song` for `inARow` clean runs in a row
    /// of the whole song, in the recent days ending at `date`
    /// (``PracticeVocabulary/PracticeMethod/recentWindow(endingAt:calendar:)``), and the tempo
    /// held then, as ``heldTempoLines(for:in:inARow:calendar:)`` reads
    /// it; nil if it wasn't. Reads the song's sessions newest first, a
    /// few at a time, and stops once that day is whole: a session begun
    /// before the day before it can't add to it.
    public func heldTempo(
        ofSong song: SongID, for person: Person, before date: Date, inARow: Int,
        calendar: Calendar = .current
    ) throws -> DayTempo? {
        guard let recordID = try existingRecord(of: song)?.persistentModelID,
            let recent = PracticeMethod.recentWindow(endingAt: date, calendar: calendar)
        else { return nil }
        let wanted = SessionsWanted(of: person, onSong: recordID, in: recent)
        var lines = HeldTempoLines.Builder()
        try readNewestFirst(
            Self.heldTempoPage, at: \.startedAt, fetch: wanted.newestFirst
        ) { page in
            for session in page {
                Self.hold(session, in: &lines, inARow: inARow, calendar: calendar)
            }
            guard let oldest = page.last?.startedAt,
                let held = lines.latestDayHeld(ofSong: song),
                let dayBefore = calendar.date(byAdding: .day, value: -1, to: held)
            else { return .goOn }
            return oldest < dayBefore ? .stop : .goOn
        }
        guard let day = lines.latestDayHeld(ofSong: song), let bpm = lines.latestHeld(ofSong: song)
        else { return nil }
        return DayTempo(day: day, bpm: bpm)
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
    /// The tempo it was last played at, in its own step.
    public let lastTempoBPM: Int?
}

extension Journal {
    /// What `person` played of `song` in `interval`, held for `inARow`
    /// clean runs in a row: its own finished sessions, with their steps
    /// and reps in two fetches, in a context of its own that never saves,
    /// each copied once into facts that its lines and its momentum both
    /// read. Its sections are named as the song names them now, from the
    /// song's few sections, never from every rep.
    public func recentPractice(
        ofSong song: SongID, for person: Person, in interval: DateInterval, inARow: Int,
        calendar: Calendar = .current
    ) throws -> RecentSongPractice {
        guard let record = try existingRecord(of: song) else {
            return RecentSongPractice(
                sessions: [], lines: HeldTempoLines(songs: [:], sections: [:]), tempo: nil,
                sectionNames: [:], lastTempoBPM: nil)
        }
        let reading = ModelContext(container)
        reading.autosaveEnabled = false
        let wanted = SessionsWanted(of: person, onSong: record.persistentModelID, in: interval)
        let sessions = try Self.withReps(wanted.oldestFirst(), in: reading)
        let facts = sessions.map { SessionFacts($0, song: song, calendar: calendar) }
        let (tempo, names) = (record.tempo, record.sectionNames)
        var lines = HeldTempoLines.Builder()
        for session in facts {
            Self.hold(session, at: tempo, sectionNames: { names }, in: &lines, inARow: inARow)
        }
        return RecentSongPractice(
            sessions: facts, lines: lines.lines, tempo: tempo, sectionNames: names,
            // Oldest first, so the last with a tempo is the latest.
            lastTempoBPM: sessions.compactMap(\.songTempoBPM).last)
    }
}
