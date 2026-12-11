import Foundation
import Journal

extension PracticeReport {
    /// The report's days at a glance, a line each, for the top of a
    /// review: the days practiced and the minutes against the plan, the
    /// cold runs clean, each chord change's first, best and last minute
    /// timed, and how the sessions felt. "Practiced on 4 days: 95 of 120
    /// min", "Cold runs clean: 3 of 5", "Chord changes in a minute, G→C:
    /// first 18, best 22, last 19", "Felt: 1 too hard, 3 about right". A
    /// line with nothing to say is left out, and with no session, all.
    public func summary(calendar: Calendar = .current) -> [String] {
        guard !sessions.isEmpty else { return [] }
        return [practiceLine(calendar: calendar), coldRunsLine, changesLine, feelingsLine]
            .compactMap { $0 }
    }

    /// "Practiced on 4 days: 95 of 120 min", the seconds added before
    /// they are rounded: four sittings of 7 min 30 s are 30 min, not 32.
    private func practiceLine(calendar: Calendar) -> String {
        let days = Set(sessions.map { calendar.startOfDay(for: $0.startedAt) }).count
        let seconds = sessions.map { $0.practicedSeconds ?? Double($0.practicedMinutes) * 60 }
        let practiced = Int((seconds.reduce(0, +) / 60).rounded())
        let planned = sessions.map(\.plannedMinutes).reduce(0, +)
        return "Practiced on \(days) \(days == 1 ? "day" : "days"): \(practiced) of \(planned) min"
    }

    /// "Cold runs clean: 3 of 5"; nil with none, as in a report from
    /// before reps were kept.
    private var coldRunsLine: String? {
        let coldRuns = sessions.flatMap(\.steps).flatMap { $0.reps ?? [] }.filter(\.isColdRun)
        guard !coldRuns.isEmpty else { return nil }
        return "Cold runs clean: \(coldRuns.filter(\.isClean).count) of \(coldRuns.count)"
    }

    /// "Chord changes in a minute, G→C: first 18, best 22, last 19; D→G:
    /// 12": each change's first minute timed, its best, which the drill
    /// tracks, and its last; a change timed once by its one, in the order
    /// first timed; nil with none.
    private var changesLine: String? {
        var order: [String] = []
        var counts: [String: [Int]] = [:]
        let minutes = sessions.sorted { $0.startedAt < $1.startedAt }
            .flatMap(\.steps).flatMap { $0.changes ?? [] }
        for minute in minutes {
            if counts[minute.change] == nil { order.append(minute.change) }
            counts[minute.change, default: []].append(minute.count)
        }
        guard !order.isEmpty else { return nil }
        let trends = order.map { change in
            let counts = counts[change, default: []]
            guard counts.count > 1, let first = counts.first, let best = counts.max(),
                let last = counts.last
            else { return "\(change): \(counts.first.map(String.init) ?? "")" }
            return "\(change): first \(first), best \(best), last \(last)"
        }
        return "Chord changes in a minute, " + trends.joined(separator: "; ")
    }

    /// "Felt: 1 too hard, 3 about right", hardest first; nil with none
    /// rated.
    private var feelingsLine: String? {
        let felt = sessions.compactMap { $0.feeling.flatMap(PracticeSession.Feeling.init) }
        guard !felt.isEmpty else { return nil }
        let counts = PracticeSession.Feeling.allCases.compactMap { feeling -> String? in
            let count = felt.filter { $0 == feeling }.count
            return count == 0 ? nil : "\(count) \(feeling.wordInSentence)"
        }
        return "Felt: " + counts.joined(separator: ", ")
    }
}
