import Foundation
import Journal
import Practice
import PracticeVocabulary

/// What "Are you getting better?" (docs/design.md, *Progress*) takes of
/// one span's sessions, gathered as the journal's long read hands over
/// each slice (`Journal.readSliceBySlice`), so no session is kept past
/// its slice: the tempos held, each session's share clean and each cold
/// run.
@MainActor
public struct GettingBetterSessions {
    /// Each item's fastest tempo held for the method's clean runs in a
    /// row, cold runs aside, on each day.
    private var heldEachDay: [PracticeItem: [DayNumber: Int]] = [:]
    /// Each session's share of reps played clean, cold runs aside; none
    /// for a session without a rep.
    public private(set) var cleanShares: [Double] = []
    /// Each cold run, 1 when clean.
    public private(set) var coldRuns: [Double] = []

    /// None gathered yet.
    public init() {}

    /// Each item's tempos held, a day each, oldest first.
    public var heldTempos: [PracticeItem: [Int]] {
        heldEachDay.mapValues { days in days.sorted { $0.key < $1.key }.map(\.value) }
    }

    /// Adds `sessions`, `journal` reading their reps against their items.
    public mutating func add(_ sessions: [PracticeSession], from journal: Journal) {
        for session in sessions {
            for (item, reps) in journal.itemReps(of: session) {
                guard let item else { continue }
                let days = Journal.heldTempoEachDay(of: reps, inARow: PracticeRules().cleanToPass)
                heldEachDay[item, default: [:]].merge(days, uniquingKeysWith: max)
            }
            let reps = session.orderedSteps.flatMap(\.orderedReps)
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
