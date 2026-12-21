import Foundation
import Journal
import Practice
import PracticeVocabulary

/// What Progress takes from each session, copied as the journal's long
/// read hands over each slice (`Journal.tempoHistory`), so no session is
/// kept past its slice: from every one, its steps paced; from those begun
/// in its range, the rest.
@MainActor
struct RangeSessions {
    /// The range's days, up to the moment read.
    let span: DateInterval
    let calendar: Calendar
    /// The sessions begun in the range.
    private(set) var count = 0
    /// Each rated session's start and feeling.
    private(set) var feelings: [(start: Date, feeling: PracticeSession.Feeling)] = []
    /// Each session's share of reps played clean, cold runs aside.
    private(set) var clean: [ProgressModel.SessionClean] = []
    /// Each day's seconds practiced and minutes planned in sessions.
    private(set) var days: [Date: (seconds: Double, plannedMinutes: Int)] = [:]
    /// The reps read against their items, cold runs aside.
    private(set) var itemReps: [BestTimes.Rep] = []
    /// Every rep, for what we noticed.
    private(set) var reps: [Noticed.Rep] = []
    /// Every step paced as its session ended, ever.
    private(set) var paced: [PacedStep] = []

    /// Copies what Progress shows of each of `sessions`: its steps paced,
    /// and, begun in the range, the rest, `journal` reading its reps
    /// against their items.
    mutating func add(_ sessions: [PracticeSession], from journal: Journal) {
        for session in sessions {
            paced += session.pacedSteps
            if session.startedAt >= span.start && session.startedAt < span.end {
                add(session, from: journal)
            }
        }
    }

    private mutating func add(_ session: PracticeSession, from journal: Journal) {
        count += 1
        if let feeling = session.feeling { feelings.append((session.startedAt, feeling)) }
        let reps = ProgressModel.reps(in: session)
        let warm = reps.filter { !$0.isColdRun }
        if !warm.isEmpty {
            clean.append(
                ProgressModel.SessionClean(
                    date: session.startedAt,
                    share: Double(warm.filter(\.isClean).count) / Double(warm.count)))
        }
        let day = calendar.startOfDay(for: session.startedAt)
        days[day, default: (0, 0)].seconds += session.practicedSeconds ?? 0
        days[day, default: (0, 0)].plannedMinutes += session.plannedMinutes
        self.reps += reps.map {
            Noticed.Rep(at: $0.playedAt, isClean: $0.isClean, isColdRun: $0.isColdRun)
        }
        itemReps += journal.itemReps(of: session).flatMap { item, reps in
            reps.filter { !$0.isColdRun }.map {
                BestTimes.Rep(at: $0.playedAt, isClean: $0.isClean, item: item)
            }
        }
    }
}
