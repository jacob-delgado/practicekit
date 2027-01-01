import Coaching
import Foundation
import Journal
import Practice
import PracticeVocabulary

/// Are you getting better? (docs/design.md, *Progress*): the last 7 days
/// against the 30 before them, measure by measure, best clean tempo first.
extension ProgressModel {
    /// The last 7 days against the 30 before them, whatever the range
    /// shown, each span's sessions a slice a turn of the main actor:
    /// weeks of daily practice are thousands of reps, which read at once
    /// held it past the bar.
    func measuresOfGettingBetter(for person: Person, now: Date) async throws -> [Measure] {
        guard let spans = GettingBetterSpans(endingOn: now, calendar: calendar) else { return [] }
        let recent = try await sessionFacts(of: person, in: spans.recent)
        let before = try await sessionFacts(of: person, in: spans.before)
        let tempo = bestCleanTempo(recent: recent.heldEachDay, before: before.heldEachDay)
        return [
            tempo,
            Self.cleanReps(
                recent: recent.cleanShares, before: before.cleanShares, besideTempo: tempo.trend),
            Self.coldRunsClean(recent: recent.coldRuns, before: before.coldRuns),
            try chordChanges(of: person, in: spans),
            try await cardsRightFirstTime(of: person, in: spans),
        ]
    }

    /// What the measures take of `person`'s sessions on the days of
    /// `span`, read a slice at a time.
    private func sessionFacts(
        of person: Person, in span: DateInterval
    ) async throws -> GettingBetterSessions {
        var facts = GettingBetterSessions()
        try await journal.readSliceBySlice(
            of: person, in: span, calendar: calendar,
            each: { [journal] in facts.add($0, from: journal) }, sessionsRead: { _ in })
        return facts
    }

    /// The tempo held for the method's clean runs in a row, as the tempo
    /// chart draws it: one lucky run, which the verdict once compared,
    /// overstated it.
    private func bestCleanTempo(
        recent: [PracticeItem: [DayNumber: Int]], before: [PracticeItem: [DayNumber: Int]]
    ) -> Measure {
        let tempos = GettingBetter.dailySharesOfOwnAverage(recent: recent, before: before)
        let comparison = Comparison(recent: tempos.recent, before: tempos.before)
        let inARow = PracticeRules().cleanToPass
        let toStart = GettingBetter.toStart(
            recentDays: recent.values.flatMap(\.keys),
            anyBefore: before.values.contains { !$0.isEmpty })
        return Measure(
            name: "Best clean tempo", comparison: comparison,
            figures: comparison.changeFigure(more: "faster", fewer: "slower"),
            wording: Measure.Wording(
                about:
                    "Each day's best tempo held for \(inARow) clean runs in a row (the tempo the chart below draws; if it rose during them, the slowest counts), each song, section, scale and chord change against its own earlier average",
                things: "days",
                toStart: tempoToStart(toStart, inARow: inARow)))
    }

    /// What starts best clean tempo: the goal first, then when it
    /// compares, by which span holds what was held.
    private func tempoToStart(_ toStart: GettingBetter.ToStart, inARow: Int) -> String {
        switch toStart {
        case .first:
            "To start it, play a song, section, scale or chord change \(inARow) times clean in a row in a session, then the same one again a week or more later."
        case .again:
            "To start it, play one you held in the 30 days before (a song, section, scale or chord change) \(inARow) times clean in a row again, in a session."
        case .againAWeekAfter(let first):
            "What you played \(inARow) clean in a row on \(said(first)) compares once it's a week old: to start it, play it \(inARow) clean in a row again on or after \(said(first, plusDays: 7))."
        }
    }

    /// "Dec 25": `day`, or `days` after it, as a week after the day
    /// something was done is when it falls in the 30 days before.
    private func said(_ day: DayNumber, plusDays days: Int = 0) -> String {
        let date = calendar.date(byAdding: .day, value: days, to: day.start(in: calendar))
        return (date ?? day.start(in: calendar)).formatted(.dateTime.month().day())
    }

    /// Clean reps, said beside best clean tempo's verdict, `tempo`: a
    /// clean share steady or lower while the tempo rose is the method
    /// working, and says so, so a student isn't steered off tempo.
    private static func cleanReps(
        recent: [Double], before: [Double], besideTempo tempo: Trend
    )
        -> Measure
    {
        let comparison = Comparison(recent: recent, before: before)
        return Measure(
            name: "Clean reps", comparison: comparison,
            figures: comparison.cleanSharesFigure(besideTempo: tempo),
            wording: Measure.Wording(
                about: "Share of reps played clean, at the tempo you were working at",
                things: "sessions",
                toStart:
                    "To start it, mark reps Clean or Miss in a session. It compares once there are some in the last 7 days and in the 30 before."
            ))
    }

    private static func coldRunsClean(recent: [Double], before: [Double]) -> Measure {
        let comparison = Comparison(recent: recent, before: before)
        return Measure(
            name: "Cold runs clean", comparison: comparison, figures: comparison.cleanFigure,
            wording: Measure.Wording(
                about:
                    "Each day's first play of a song, before practicing it: what stuck from last time",
                things: "cold runs",
                toStart:
                    "To start it, begin a session with a song: it starts with a cold run. It compares once there are some in the last 7 days and in the 30 before."
            ))
    }

    private func chordChanges(of person: Person, in spans: GettingBetterSpans) throws -> Measure {
        let recent = try journal.changeHistory(for: person, in: spans.recent)
        let before = try journal.changeHistory(for: person, in: spans.before)
        // Each pair's best minute a day, as the chart draws it, against
        // its own earlier days: a hard new pair is slower, not a sign the
        // old one slipped, and one evening's drills are one day.
        let bestEachDay = { [calendar] (minutes: [ChangeMinute]) in
            GettingBetter.bestEachDay(
                Dictionary(grouping: minutes, by: \.change).mapValues {
                    $0.map { (at: $0.at, value: $0.count) }
                },
                calendar: calendar)
        }
        let counts = GettingBetter.dailySharesOfOwnAverage(
            recent: bestEachDay(recent), before: bestEachDay(before))
        let comparison = Comparison(recent: counts.recent, before: counts.before)
        let toStart = GettingBetter.toStart(
            recentDays: recent.map { DayNumber($0.at, in: calendar) }, anyBefore: !before.isEmpty)
        return Measure(
            name: "Chord changes per minute", comparison: comparison,
            figures: comparison.changeFigure(more: "more", fewer: "fewer"),
            wording: Measure.Wording(
                about:
                    "Each day's best one-minute drill of the same chord changes (the minute the chart below draws), each change against its own earlier days",
                things: "days",
                toStart: changesToStart(toStart)))
    }

    /// What starts chord changes per minute: the goal first, then when it
    /// compares, by which span holds a timed minute.
    private func changesToStart(_ toStart: GettingBetter.ToStart) -> String {
        switch toStart {
        case .first:
            "To start it, time a minute of a chord change in a session, then the same change again a week or more later."
        case .again:
            "To start it, time again a chord change you timed in the 30 days before."
        case .againAWeekAfter(let first):
            "What you timed on \(said(first)) compares once it's a week old: to start it, time the same change again on or after \(said(first, plusDays: 7))."
        }
    }

    private func cardsRightFirstTime(
        of person: Person, in spans: GettingBetterSpans
    ) async throws -> Measure {
        let comparison = Comparison(
            recent: try await rightFirstTime(of: person, in: spans.recent),
            before: try await rightFirstTime(of: person, in: spans.before))
        return Measure(
            name: "Cards right first time", comparison: comparison,
            figures: comparison.sharesFigure.map { "\($0) right" },
            wording: Measure.Wording(
                about: "Flash cards right the first time they came up each day",
                things: "days",
                toStart:
                    "To start it, answer flash cards in Theory and Cards. It compares once there are some in the last 7 days and in the 30 before."
            ))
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

    /// Each day's share of `person`'s flash cards right the first time in
    /// `interval`.
    func rightFirstTime(of person: Person, in interval: DateInterval) async throws -> [Double] {
        let answers = try await journal.cardAnswers(for: person, in: interval).map {
            GettingBetter.Answer(cardID: $0.cardID, at: $0.answeredAt, wasRight: $0.wasRight)
        }
        return GettingBetter.rightFirstTime(answers, calendar: calendar)
    }
}
