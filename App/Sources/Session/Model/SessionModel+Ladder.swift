import Foundation
import Journal
import Library
import Practice

/// Where a pass leaves the tempo (docs/design.md, *The method*).
extension SessionModel {
    /// Where the step's pass leaves its tempo, and the tempo to play next
    /// time; nil before it passes over its own stretch at a known tempo,
    /// and in a step whose runs aren't charted.
    var ladder: PracticeProgress.TempoLadder? { ladders[run.index] }

    /// Works out where the step's pass leaves its tempo: the best this
    /// session has held over the step's own stretch, against the best held
    /// on each earlier day.
    func noteLadder() {
        guard run.step.kind.chartsRuns, let line = stepLine, let person = record.person else {
            return
        }
        let calendar = Calendar.current
        problems.attempt(.notRead("the tempo for next time")) { [self] in
            let held = try journal.heldTempoLines(
                of: [record], inARow: rules.cleanToPass, calendar: calendar)
            guard let passed = held.days(of: line).map(\.bpm).max() else { return }
            ladders[run.index] = PracticeProgress.TempoLadder(
                passedBPM: passed, earlierDays: try earlierDays(on: line, for: person),
                fullSpeedBPM: songPlaying.fullSpeedBPM, rules: rules)
        }
    }

    /// `line`'s best tempo held on each day before the session's.
    private func earlierDays(on line: TempoLine, for person: Person) throws -> [Int] {
        if let days = earlierDays[line] { return days }
        let calendar = Calendar.current
        let before = DateInterval(
            start: .distantPast, end: calendar.startOfDay(for: record.startedAt))
        let days = try journal.heldTempoLines(
            for: person, in: before, inARow: rules.cleanToPass, calendar: calendar
        ).days(of: line).map(\.bpm)
        earlierDays[line] = days
        return days
    }

    /// The tempo line the step's runs chart on: its part's, or the whole
    /// song's.
    private var stepLine: TempoLine? {
        guard let path = record.songPath else { return nil }
        if case .part(_, let part) = stepSong {
            return TempoLine(songPath: path, sectionID: part.id)
        }
        return TempoLine(songPath: path, sectionID: nil)
    }
}
