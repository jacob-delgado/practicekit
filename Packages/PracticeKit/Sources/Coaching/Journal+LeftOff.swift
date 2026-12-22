import Foundation
import Journal
import Practice
import PracticeVocabulary

extension Journal {
    /// Where `person` left `recent`, a song of their latest sessions, off
    /// as of `now` (``Practice/PracticeProgress/leftOff(held:lastPlayed:today:calendar:)``),
    /// held for `inARow` clean runs in a row, as Today reads it for its
    /// play-throughs. The tempo held is read from the recent days, or,
    /// after a break, from all before it; a session's start reads the
    /// song's whole history (``SongPracticed/init(of:_:)``) to the same
    /// answer.
    public func leftOff(
        of recent: RecentSong, for person: Person, at now: Date, inARow: Int,
        calendar: Calendar = .current
    ) throws -> LeftOff? {
        let lastPlayed = recent.lastPlayed
        // Every day kept, through today's.
        let ever = DayNumber(.distantPast, in: calendar)...DayNumber(now, in: calendar)
        let held =
            PracticeProgress.isABreak(
                sinceLastPlayedOn: lastPlayed?.day, today: now, calendar: calendar)
            ? try heldTempo(
                ofSong: recent.song, for: person, days: ever, inARow: inARow, calendar: calendar)
            : try heldTempo(
                ofSong: recent.song, for: person, asOf: now, inARow: inARow, calendar: calendar)
        return PracticeProgress.leftOff(
            held: held.map { [($0.day, $0.bpm)] } ?? [],
            lastPlayed: lastPlayed.map { ($0.day, $0.bpm) }, today: now, calendar: calendar)
    }
}
