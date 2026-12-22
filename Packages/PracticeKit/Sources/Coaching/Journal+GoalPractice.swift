import Foundation
import Journal
import Practice
import PracticeVocabulary

extension Journal {
    /// `person`'s practice as goals measure it, on the days from `first`
    /// through `now`'s in `calendar`: what each step's reps worked on and
    /// the minutes practiced, in the sessions on those days, each on the
    /// day it began where it began.
    public func practice(
        of person: Person, from first: DayNumber, asOf now: Date, calendar: Calendar
    ) throws -> PracticeProgress.DayTotals {
        let start = first.start(in: calendar)
        let sessions = try sessions(
            for: person, onDaysIn: DateInterval(start: start, end: max(start, now)),
            calendar: calendar)
        let steps = sessions.flatMap { itemReps(of: $0) }.map { item, reps in
            PracticeProgress.ItemReps(
                item: item,
                reps: reps.map {
                    PracticeProgress.Rep(
                        isClean: $0.isClean, isColdRun: $0.isColdRun, tempo: $0.tempo,
                        songTempo: $0.songTempo)
                })
        }
        let seconds = sessions.compactMap(\.practicedSeconds).reduce(0, +)
        return PracticeProgress.DayTotals(steps: steps, minutes: Int(seconds / 60))
    }
}
