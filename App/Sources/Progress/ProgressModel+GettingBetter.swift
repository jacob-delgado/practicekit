import Foundation
import Journal
import Practice
import PracticeVocabulary
import SwiftData

/// Are you getting better? (docs/design.md, *Progress*): the last 7 days
/// against the 30 before them, measure by measure, best clean tempo first.
extension ProgressModel {
    /// The last 7 days and the 30 before them.
    private struct Spans {
        let recent: DateInterval
        let before: DateInterval
    }

    /// The last 7 days against the 30 before them, whatever the range shown.
    func measuresOfGettingBetter(for person: Person, now: Date) throws -> [Measure] {
        guard let journal,
            let weekAgo = calendar.date(byAdding: .day, value: -7, to: now),
            let monthBefore = calendar.date(byAdding: .day, value: -37, to: now)
        else { return [] }
        let spans = Spans(
            recent: DateInterval(start: weekAgo, end: now),
            before: DateInterval(start: monthBefore, end: weekAgo))
        let recent = try journal.sessions(for: person, in: spans.recent)
        let before = try journal.sessions(for: person, in: spans.before)
        return [
            try bestCleanTempo(recent: recent, before: before),
            Self.cleanReps(recent: recent, before: before),
            Self.coldRunsClean(recent: recent, before: before),
            try chordChanges(of: person, in: spans),
            try cardsRightFirstTime(of: person, in: spans),
        ]
    }

    /// The tempo held for the method's clean runs in a row, as the tempo
    /// chart draws it: one lucky run, which the verdict once compared,
    /// overstated it.
    private func bestCleanTempo(
        recent: [PracticeSession], before: [PracticeSession]
    ) throws -> Measure {
        let tempos = GettingBetter.sharesOfOwnAverage(
            recent: try heldTempos(in: recent), before: try heldTempos(in: before))
        let comparison = Comparison(recent: tempos.recent, before: tempos.before)
        let inARow = AppSettings.rules.cleanToPass
        return Measure(
            name: "Best clean tempo", comparison: comparison,
            figures: comparison.changeFigure(more: "faster", fewer: "slower"),
            wording: Measure.Wording(
                about:
                    "Tempo held for \(inARow) clean runs in a row each day, the slowest of the \(inARow), on the same songs, scales and changes, against their own earlier average",
                things: "days held",
                toStart:
                    "Play a song, scale or change \(inARow) times clean in a row this week, as you did in the month before, to start it."
            ))
    }

    private static func cleanReps(recent: [PracticeSession], before: [PracticeSession]) -> Measure {
        func clean(_ sessions: [PracticeSession]) -> [Double] {
            sessions.compactMap { session in
                let reps = Self.reps(in: session).filter { !$0.isColdRun }
                return reps.isEmpty
                    ? nil : Double(reps.filter(\.isClean).count) / Double(reps.count)
            }
        }
        let comparison = Comparison(recent: clean(recent), before: clean(before))
        return Measure(
            name: "Clean reps", comparison: comparison,
            figures: comparison.sharesFigure.map { "\($0) clean" },
            wording: Measure.Wording(
                about: "Share of reps played clean, at the tempo you were working at",
                things: "sessions",
                toStart: "Mark reps Clean or Miss in a session to start it."))
    }

    private static func coldRunsClean(
        recent: [PracticeSession], before: [PracticeSession]
    ) -> Measure {
        func coldRuns(_ sessions: [PracticeSession]) -> [Double] {
            sessions.compactMap { session in
                Self.reps(in: session).first(where: \.isColdRun).map { $0.isClean ? 1 : 0 }
            }
        }
        let comparison = Comparison(recent: coldRuns(recent), before: coldRuns(before))
        return Measure(
            name: "Cold runs clean", comparison: comparison, figures: comparison.cleanFigure,
            wording: Measure.Wording(
                about:
                    "Each day's first play of a song, before practicing it: what stuck from last time",
                things: "cold runs",
                toStart: "A session on a song starts with one."))
    }

    private func chordChanges(of person: Person, in spans: Spans) throws -> Measure {
        let drills = try journal?.container.mainContext.fetch(FetchDescriptor<ChangeDrill>()) ?? []
        let mine = drills.filter { $0.personID == person.id }
        // Each pair against its own earlier drills: a hard new pair is
        // slower, not a sign the old one slipped.
        func byChange(_ drills: [ChangeDrill]) -> [String: [Int]] {
            Dictionary(grouping: drills, by: \.change).mapValues { $0.map(\.count) }
        }
        let counts = GettingBetter.sharesOfOwnAverage(
            recent: byChange(mine.filter { $0.at >= spans.recent.start }),
            before: byChange(
                mine.filter { $0.at >= spans.before.start && $0.at < spans.before.end }))
        let comparison = Comparison(recent: counts.recent, before: counts.before)
        return Measure(
            name: "Chord changes per minute", comparison: comparison,
            figures: comparison.changeFigure(more: "more", fewer: "fewer"),
            wording: Measure.Wording(
                about: "One-minute drills of the same pairs, each against its own earlier drills",
                things: "drills",
                toStart:
                    "Time a minute of a pair this week that you timed in the month before to start it."
            ))
    }

    private func cardsRightFirstTime(of person: Person, in spans: Spans) throws -> Measure {
        let comparison = Comparison(
            recent: try rightFirstTime(of: person, in: spans.recent),
            before: try rightFirstTime(of: person, in: spans.before))
        return Measure(
            name: "Cards right first time", comparison: comparison,
            figures: comparison.sharesFigure.map { "\($0) right" },
            wording: Measure.Wording(
                about: "Flash cards right the first time they came up each day",
                things: "days",
                toStart: "Answer flash cards in Theory and Cards to start it."))
    }

    /// The day the first comparison comes, for someone who practiced on
    /// `practiceDays`, when none of `measures` has a verdict yet and that
    /// day is still to come; nil when the measures have something to say.
    static func firstComparison(
        after practiceDays: [Date], now: Date, measures: [Measure], calendar: Calendar
    ) -> Date? {
        guard measures.allSatisfy({ $0.trend == .notEnoughYet }) else { return nil }
        let day = Comparison.firstVerdictDay(
            practiceDays: practiceDays, today: now, calendar: calendar)
        return day > calendar.startOfDay(for: now) ? day : nil
    }

    /// Each item's fastest tempo held for the method's clean runs in a
    /// row, cold runs aside, on each day of `sessions`.
    private func heldTempos(in sessions: [PracticeSession]) throws -> [PracticeItem: [Int]] {
        guard let journal else { return [:] }
        var held: [PracticeItem: [Date: Int]] = [:]
        for session in sessions {
            for (item, reps) in try journal.itemReps(of: session) {
                guard let item else { continue }
                let days = Journal.heldTempoEachDay(
                    of: reps, inARow: AppSettings.rules.cleanToPass, calendar: calendar)
                held[item, default: [:]].merge(days, uniquingKeysWith: max)
            }
        }
        return held.mapValues { Array($0.values) }
    }

    /// Each day's share of `person`'s flash cards right the first time in
    /// `interval`.
    func rightFirstTime(of person: Person, in interval: DateInterval) throws -> [Double] {
        guard let journal else { return [] }
        let answers = try journal.cardAnswers(for: person, in: interval).map {
            GettingBetter.Answer(cardID: $0.cardID, at: $0.answeredAt, wasRight: $0.wasRight)
        }
        return GettingBetter.rightFirstTime(answers, calendar: calendar)
    }
}
