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
        for session in try context.fetch(descriptor) {
            guard let song = session.songID else { continue }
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

    /// The tempo `person` last held `song` at for `inARow` clean runs in a
    /// row of the whole song, before `date`: its latest day held, as
    /// ``heldTempoLines(for:in:inARow:calendar:)`` reads it; nil if it
    /// never was. Reads the song's sessions newest first, a few at a
    /// time, and stops once that day is whole: a session begun before the
    /// day before it can't add to it.
    public func heldTempo(
        ofSong song: SongID, for person: Person, before date: Date, inARow: Int,
        calendar: Calendar = .current
    ) throws -> Int? {
        guard let recordID = try existingRecord(of: song)?.persistentModelID else { return nil }
        let personID = person.persistentModelID
        var descriptor = FetchDescriptor<PracticeSession>(
            predicate: #Predicate {
                $0.song?.persistentModelID == recordID
                    && $0.person.persistentModelID == personID && $0.startedAt < date
                    && $0.endedAt != nil
            },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        descriptor.fetchLimit = Self.heldTempoPage
        var lines = HeldTempoLines.Builder()
        while true {
            let page = try context.fetch(descriptor)
            for session in page {
                Self.hold(session, in: &lines, inARow: inARow, calendar: calendar)
            }
            guard page.count == Self.heldTempoPage, let oldest = page.last?.startedAt else { break }
            if let held = lines.latestDayHeld(ofSong: song),
                let dayBefore = calendar.date(byAdding: .day, value: -1, to: held),
                oldest < dayBefore
            {
                break
            }
            descriptor.fetchOffset = (descriptor.fetchOffset ?? 0) + page.count
        }
        return lines.latestHeld(ofSong: song)
    }
}
