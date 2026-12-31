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
        return [
            Self.bestCleanTempo(recent: recent.heldTempos, before: before.heldTempos),
            Self.cleanReps(recent: recent.cleanShares, before: before.cleanShares),
            Self.coldRunsClean(recent: recent.coldRuns, before: before.coldRuns),
            try chordChanges(of: person, in: spans),
            try await cardsRightFirstTime(of: person, in: spans),
        ]
    }

    /// What the measures take of `person`'s sessions on the days of
    /// `span`, read a slice at a time.
    private func sessionFacts(
        of person: Person, in span: DateInterval
    ) async throws -> SessionFacts {
        var facts = SessionFacts()
        try await journal.readSliceBySlice(
            of: person, in: span, calendar: calendar,
            each: { [journal] in facts.add($0, from: journal) }, sessionsRead: { _ in })
        return facts
    }

    /// The tempo held for the method's clean runs in a row, as the tempo
    /// chart draws it: one lucky run, which the verdict once compared,
    /// overstated it.
    private static func bestCleanTempo(
        recent: [PracticeItem: [Int]], before: [PracticeItem: [Int]]
    ) -> Measure {
        let tempos = GettingBetter.sharesOfOwnAverage(recent: recent, before: before)
        let comparison = Comparison(recent: tempos.recent, before: tempos.before)
        let inARow = PracticeRules().cleanToPass
        return Measure(
            name: "Best clean tempo", comparison: comparison,
            figures: comparison.changeFigure(more: "faster", fewer: "slower"),
            wording: Measure.Wording(
                about:
                    "Tempo held for \(inARow) clean runs in a row each day, the slowest of the \(inARow), on the same songs, scales and changes, against their own earlier average",
                things: "days held",
                toStart:
                    "Play a song, scale or change \(inARow) times clean in a row in the last 7 days, as you did in the 30 days before, to start it."
            ))
    }

    private static func cleanReps(recent: [Double], before: [Double]) -> Measure {
        let comparison = Comparison(recent: recent, before: before)
        return Measure(
            name: "Clean reps", comparison: comparison,
            figures: comparison.sharesFigure.map { "\($0) clean" },
            wording: Measure.Wording(
                about: "Share of reps played clean, at the tempo you were working at",
                things: "sessions",
                toStart: "Mark reps Clean or Miss in a session to start it."))
    }

    private static func coldRunsClean(recent: [Double], before: [Double]) -> Measure {
        let comparison = Comparison(recent: recent, before: before)
        return Measure(
            name: "Cold runs clean", comparison: comparison, figures: comparison.cleanFigure,
            wording: Measure.Wording(
                about:
                    "Each day's first play of a song, before practicing it: what stuck from last time",
                things: "cold runs",
                toStart: "A session on a song starts with one."))
    }

    private func chordChanges(of person: Person, in spans: GettingBetterSpans) throws -> Measure {
        // Each pair against its own earlier drills: a hard new pair is
        // slower, not a sign the old one slipped.
        func byChange(in span: DateInterval) throws -> [String: [Int]] {
            let minutes = try journal.changeHistory(for: person, in: span)
            return Dictionary(grouping: minutes, by: \.change).mapValues { $0.map(\.count) }
        }
        let counts = GettingBetter.sharesOfOwnAverage(
            recent: try byChange(in: spans.recent), before: try byChange(in: spans.before))
        let comparison = Comparison(recent: counts.recent, before: counts.before)
        return Measure(
            name: "Chord changes per minute", comparison: comparison,
            figures: comparison.changeFigure(more: "more", fewer: "fewer"),
            wording: Measure.Wording(
                about: "One-minute drills of the same pairs, each against its own earlier drills",
                things: "drills",
                toStart:
                    "Time a minute of a pair in the last 7 days that you timed in the 30 days before, to start it."
            ))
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

    /// Each day's share of `person`'s flash cards right the first time in
    /// `interval`.
    func rightFirstTime(of person: Person, in interval: DateInterval) async throws -> [Double] {
        let answers = try await journal.cardAnswers(for: person, in: interval).map {
            GettingBetter.Answer(cardID: $0.cardID, at: $0.answeredAt, wasRight: $0.wasRight)
        }
        return GettingBetter.rightFirstTime(answers, calendar: calendar)
    }
}

/// What the measures of getting better take of one span's sessions,
/// gathered a slice at a time: no slice's sessions outlive their read.
private struct SessionFacts {
    /// Each item's fastest tempo held for the method's clean runs in a
    /// row, cold runs aside, on each day.
    private var heldEachDay: [PracticeItem: [DayNumber: Int]] = [:]
    /// Each session's share of reps played clean, cold runs aside; none
    /// for a session without a rep.
    private(set) var cleanShares: [Double] = []
    /// Each cold run, 1 when clean.
    private(set) var coldRuns: [Double] = []

    /// Each item's tempos held, a day each.
    var heldTempos: [PracticeItem: [Int]] { heldEachDay.mapValues { Array($0.values) } }

    /// Adds `sessions`, read from `journal`.
    @MainActor
    mutating func add(_ sessions: [PracticeSession], from journal: Journal) {
        for session in sessions {
            for (item, reps) in journal.itemReps(of: session) {
                guard let item else { continue }
                let days = Journal.heldTempoEachDay(of: reps, inARow: PracticeRules().cleanToPass)
                heldEachDay[item, default: [:]].merge(days, uniquingKeysWith: max)
            }
            let reps = ProgressModel.reps(in: session)
            let played = reps.filter { !$0.isColdRun }
            if !played.isEmpty {
                cleanShares.append(Double(played.filter(\.isClean).count) / Double(played.count))
            }
            if let coldRun = reps.first(where: \.isColdRun) {
                coldRuns.append(coldRun.isClean ? 1 : 0)
            }
        }
    }
}
