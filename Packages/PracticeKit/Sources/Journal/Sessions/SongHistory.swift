import Foundation
import PracticeVocabulary
import SwiftData

/// What a person played of one song before a moment, from its own
/// sessions: what a session on the song starts from, and what its steps'
/// tempo ladders step from as they pass.
public struct SongHistory: Equatable, Sendable {
    /// Its lines held for clean runs in a row: the whole song's and each
    /// of its sections'.
    public let lines: HeldTempoLines
    /// Each day's cold run of the whole song, oldest first.
    public let coldRuns: [ColdRunPoint]
    /// The tempo it was last played at, in its own step.
    public let lastTempoBPM: Int?

    /// A song held on `lines`, cold run `coldRuns`, last played at
    /// `lastTempoBPM`.
    public init(lines: HeldTempoLines, coldRuns: [ColdRunPoint], lastTempoBPM: Int?) {
        self.lines = lines
        self.coldRuns = coldRuns
        self.lastTempoBPM = lastTempoBPM
    }
}

extension Journal {
    /// What `person` played of `song` before `date`, held for `inARow`
    /// clean runs: read from the song's own sessions, as a session's lines
    /// and cold runs are its own song's alone. A song's whole history can
    /// be most of a person's, so it is read in a context of its own that
    /// never saves, and only its values are kept.
    public func songHistory(
        of song: SongID, for person: Person, before date: Date, inARow: Int,
        calendar: Calendar = .current
    ) throws -> SongHistory {
        guard let recordID = try existingRecord(of: song)?.persistentModelID else {
            return SongHistory(
                lines: HeldTempoLines(songs: [:], sections: [:]), coldRuns: [], lastTempoBPM: nil)
        }
        let reading = ModelContext(container)
        reading.autosaveEnabled = false
        let wanted = SessionsWanted(
            of: person, onSong: recordID, in: DateInterval(start: .distantPast, end: date))
        let sessions = try Self.withReps(wanted.oldestFirst(), in: reading)
        var lines = HeldTempoLines.Builder()
        var coldRuns = ColdRunsByDay()
        for session in sessions {
            // One copy of the session serves both folds.
            let facts = SessionFacts(session, song: song, calendar: calendar)
            let tempo = session.song?.tempo
            if let tempo {
                Self.hold(
                    facts, at: tempo, sectionNames: { session.song?.sectionNames ?? [:] },
                    in: &lines, inARow: inARow)
            }
            coldRuns.add(facts, at: tempo)
        }
        return SongHistory(
            lines: lines.lines, coldRuns: coldRuns.points[song] ?? [],
            // Oldest first, so the last with a tempo is the latest.
            lastTempoBPM: sessions.compactMap(\.songTempoBPM).last)
    }
}

extension HeldTempoLines {
    /// `line`'s days before `day`, the start of a day, oldest first: what
    /// a step passing on `day` steps from.
    public func days(of line: TempoLine, before day: Date) -> [DayTempo] {
        days(of: line).filter { $0.day < day }
    }
}
