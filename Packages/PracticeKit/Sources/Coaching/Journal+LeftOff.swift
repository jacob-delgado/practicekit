import Foundation
import Journal
import Practice
import PracticeVocabulary

extension Journal {
    /// Where `person` left `recent`, a song of their latest sessions, off
    /// as of `now` (``Practice/PracticeProgress/leftOff(held:lastPlayed:today:calendar:)``),
    /// as Today reads it for its play-throughs: the tempo held is the
    /// newest its day summaries keep in the recent days, or, after a
    /// break, ever; a session's start reads the same summaries
    /// (``SongPracticed/init(_:)``) to the same answer. A day after
    /// today's, a session begun west of the date line, counts.
    public func leftOff(
        of recent: RecentSong, for person: Person, at now: Date, calendar: Calendar = .current
    ) throws -> LeftOff? {
        let lastPlayed = recent.lastPlayed
        let first =
            PracticeProgress.isABreak(
                sinceLastPlayedOn: lastPlayed?.day, today: now, calendar: calendar)
            ? nil : PracticeMethod.recentWindow(endingOn: DayNumber(now, in: calendar))?.lowerBound
        let held = try heldTempo(ofSong: recent.song, for: person, from: first, calendar: calendar)
        return PracticeProgress.leftOff(
            held: held.map { [($0.day, $0.bpm)] } ?? [],
            lastPlayed: lastPlayed.map { ($0.day, $0.bpm) }, today: now, calendar: calendar)
    }
}
