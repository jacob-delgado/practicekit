import Foundation
import Journal
import Practice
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

    private func bestCleanTempo(
        recent: [PracticeSession], before: [PracticeSession]
    ) throws -> Measure {
        let tempos = GettingBetter.sharesOfOwnAverage(
            recent: try bestCleanTempos(in: recent), before: try bestCleanTempos(in: before))
        return Measure(
            name: "Best clean tempo",
            trend: .compare(recent: tempos.recent, before: tempos.before),
            evidence:
                "Fastest clean run each day on the same songs, scales and changes, against their own earlier best, from \(tempos.recent.count) recent and \(tempos.before.count) earlier."
        )
    }

    private static func cleanReps(recent: [PracticeSession], before: [PracticeSession]) -> Measure {
        func clean(_ sessions: [PracticeSession]) -> [Double] {
            sessions.compactMap { session in
                let reps = Self.reps(in: session).filter { !$0.isColdRun }
                return reps.isEmpty
                    ? nil : Double(reps.filter(\.isClean).count) / Double(reps.count)
            }
        }
        return Measure(
            name: "Clean reps", trend: .compare(recent: clean(recent), before: clean(before)),
            evidence:
                "Share of reps played clean, at the tempo you were working at, from \(clean(recent).count) recent and \(clean(before).count) earlier sessions."
        )
    }

    private static func coldRunsClean(
        recent: [PracticeSession], before: [PracticeSession]
    ) -> Measure {
        func coldRuns(_ sessions: [PracticeSession]) -> [Double] {
            sessions.compactMap { session in
                Self.reps(in: session).first(where: \.isColdRun).map { $0.isClean ? 1 : 0 }
            }
        }
        return Measure(
            name: "Cold runs clean",
            trend: .compare(recent: coldRuns(recent), before: coldRuns(before)),
            evidence:
                "Each day's first play of a song, before practicing it: what stuck from last time. From \(coldRuns(recent).count) recent cold runs and \(coldRuns(before).count) earlier ones."
        )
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
        return Measure(
            name: "Chord changes per minute",
            trend: .compare(recent: counts.recent, before: counts.before),
            evidence:
                "One-minute drills of the same pairs, each against its own earlier drills, from \(counts.recent.count) recent and \(counts.before.count) earlier."
        )
    }

    private func cardsRightFirstTime(of person: Person, in spans: Spans) throws -> Measure {
        let recent = try rightFirstTime(of: person, in: spans.recent)
        let before = try rightFirstTime(of: person, in: spans.before)
        return Measure(
            name: "Cards right first time",
            trend: .compare(recent: recent, before: before),
            evidence:
                "Flash cards right the first time they came up each day, from \(recent.count) recent and \(before.count) earlier days."
        )
    }

    /// Each item's fastest clean run, cold runs aside, on each day of
    /// `sessions`.
    private func bestCleanTempos(in sessions: [PracticeSession]) throws -> [PracticeItem: [Int]] {
        guard let journal else { return [:] }
        var best: [PracticeItem: [Date: Int]] = [:]
        for session in sessions {
            for (item, reps) in try journal.itemReps(of: session) {
                guard let item else { continue }
                for rep in reps where rep.isClean && !rep.isColdRun {
                    guard let bpm = rep.tempoBPM else { continue }
                    let day = calendar.startOfDay(for: rep.playedAt)
                    best[item, default: [:]][day] = max(best[item]?[day] ?? bpm, bpm)
                }
            }
        }
        return best.mapValues { Array($0.values) }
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
