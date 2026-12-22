import Foundation
import PracticeVocabulary
import SwiftData

/// Each of a person's songs' tempos, ever: the tempos held, and the cold
/// runs, as Progress's tempo chart reads them.
public struct TempoHistory: Equatable, Sendable {
    /// Each song's tempo held, each day, as
    /// ``Journal/heldTempoLines(for:in:inARow:calendar:)`` reads it.
    public let held: HeldTempoLines
    /// Each song's first cold run of the whole song each day, as
    /// ``Journal/coldRuns(for:in:calendar:)`` reads them.
    public let coldRuns: [SongID: [ColdRunPoint]]
    /// Each song's days whose cold run was over a section or a loop and
    /// none over the whole song, in order, by song.
    public let coldRunsOverALoop: [SongID: [Date]]
}

extension Journal {
    /// `person`'s tempo history from their finished sessions begun before
    /// `end`, held for `inARow` clean runs in a row: every rep they have
    /// played, read a few sessions at a time, in a context of its own, so
    /// the app stays responsive however long the history. `each` gets
    /// each slice's sessions, good only during the call, to copy what
    /// else it needs; `sessionsRead` says how far it has come. Throws
    /// `CancellationError` once its task is cancelled or their removal
    /// begins.
    public func tempoHistory(
        of person: Person, before end: Date, inARow: Int, calendar: Calendar = .current,
        each: ([PracticeSession]) throws -> Void = { _ in },
        sessionsRead: (SessionsRead) -> Void = { _ in }
    ) async throws -> TempoHistory {
        var held = HeldTempoLines.Builder()
        var coldRuns = ColdRunsByDay()
        var overALoop = ColdRunsOverALoop()
        var songs = SongsByRecord()
        try await readSliceBySlice(
            of: person, before: end, calendar: calendar,
            each: { sessions in
                // The slice's songs and reviewed songs, many to a fetch:
                // its readers read each one's song.
                if let reading = sessions.first?.modelContext {
                    try songs.read(Self.songRecords(of: sessions), in: reading)
                }
                for session in sessions {
                    let song = songs[session.song]
                    let facts = SessionFacts(session, song: song?.id)
                    let tempo = song?.tempo
                    if let tempo {
                        Self.hold(
                            facts, at: tempo, sectionNames: { session.song?.sectionNames ?? [:] },
                            in: &held, inARow: inARow)
                    }
                    coldRuns.add(facts, at: tempo)
                    overALoop.add(facts)
                }
                try each(sessions)
            },
            sessionsRead: sessionsRead)
        return TempoHistory(
            held: held.lines(in: calendar), coldRuns: coldRuns.points(in: calendar),
            coldRunsOverALoop: overALoop.days(in: calendar))
    }

    /// The records of `sessions`' songs and of the songs their steps
    /// reviewed.
    private static func songRecords(of sessions: [PracticeSession]) -> [PersistentIdentifier] {
        sessions.flatMap { session in
            [session.song?.persistentModelID]
                + (session.steps ?? []).map { $0.reviewedSong?.persistentModelID }
        }
        .compactMap(\.self)
    }
}
