import Foundation
import Journal

extension PracticeReport {
    /// The report's days at a glance, a line each, for the top of a
    /// review: the days practiced and the minutes against the plan, the
    /// cold runs clean, each chord change's first, best and last minute
    /// timed, and how the sessions felt. "Practiced on 4 days: 95 of 120
    /// minutes", "Cold runs clean: 3 of 5", "Chord changes in a minute, G→C:
    /// first 18, best 22, last 19", "Felt: 1 too hard, 3 about right". A
    /// line with nothing to say is left out, and with no session, all.
    /// Days are the person's, in their time zone.
    public func summary() -> [String] {
        guard !sessions.isEmpty else { return [] }
        return [practiceLine, coldRunsLine, changesLine, feelingsLine]
            .compactMap { $0 }
    }

    /// The name of the day `day` falls on, "Monday, Dec 7", as a review
    /// names a day where the person lives.
    public func name(ofDay day: Date) -> String {
        day.formatted(Date.FormatStyle(timeZone: calendar.timeZone).weekday(.wide).month().day())
    }

    /// What a review says above `session`'s steps, its day named where
    /// the person lives, and its song as the review names it
    /// (``name(of:)``): "Monday, Dec 7: 22 of 30 minutes, Basket Case
    /// (full speed 92 BPM), stopped early, felt about right".
    public func heading(of session: Session) -> String {
        let day = name(ofDay: session.day)
        let song = session.song.map { song in
            ", \(name(of: song))" + (session.fullSpeedBPM.map { " (full speed \($0) BPM)" } ?? "")
        }
        let ended =
            switch session.ending {
            case .stopped: ", stopped early"
            case .interrupted: ", cut short"
            case .finished, nil: ""
            }
        let felt = session.feeling.map {
            ", felt \($0.wordInSentence)"
        }
        let minutes = "\(session.practicedMinutes) of \(Self.minutes(session.plannedMinutes))"
        return "\(day): \(minutes)\(song ?? "")\(ended)\(felt ?? "")"
    }

    /// `count` minutes, spelled out, as a sentence says them: "1 minute",
    /// "30 minutes".
    private static func minutes(_ count: Int) -> String {
        "\(count) \(count == 1 ? "minute" : "minutes")"
    }

    /// "Practiced on 4 days: 95 of 120 minutes", the seconds added before
    /// they are rounded: four sittings of 7 min 30 s are 30 min, not 32.
    /// A session is never counted past a day, as a report from another
    /// Mac can say any number, and a day whose sessions only tuned isn't
    /// one practiced.
    private var practiceLine: String {
        let days = Set(sessions.filter { Self.practiced($0) > 0 }.map(\.day)).count
        let seconds = sessions.map { Self.withinADay(Self.practiced($0)) }
        let practiced = Int((seconds.reduce(0, +) / 60).rounded())
        let planned = sessions.map { Int(Self.withinADay(Double($0.plannedMinutes) * 60) / 60) }
            .reduce(0, +)
        return
            "Practiced on \(days) \(days == 1 ? "day" : "days"): \(practiced) of \(Self.minutes(planned))"
    }

    /// The seconds `session` practiced, from its minutes in a report that
    /// keeps no seconds.
    private static func practiced(_ session: Session) -> Double {
        session.practicedSeconds ?? Double(session.practicedMinutes) * 60
    }

    /// `seconds`, no fewer than none and no more than a day's.
    private static func withinADay(_ seconds: Double) -> Double {
        min(max(seconds, 0), 86_400)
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
        let felt = sessions.compactMap(\.feeling)
        guard !felt.isEmpty else { return nil }
        let counts = PracticeSession.Feeling.allCases.compactMap { feeling -> String? in
            let count = felt.filter { $0 == feeling }.count
            return count == 0 ? nil : "\(count) \(feeling.wordInSentence)"
        }
        return "Felt: " + counts.joined(separator: ", ")
    }
}
