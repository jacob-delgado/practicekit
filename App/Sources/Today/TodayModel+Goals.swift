import Foundation
import Journal
import Practice

/// Goals with a number: how they read, how far today has got, and checking
/// them off once met (docs/design.md, *Today*: tempo, clean streak, time).
extension TodayModel {
    /// What a goal's kind measures; nil for a free-text goal.
    static func measure(_ kind: Goal.Kind) -> PracticeProgress.Measure? {
        switch kind {
        case .tempo: .tempo
        case .streak: .streak
        case .time: .minutes
        case .text: nil
        }
    }

    /// The goal being added, as it will read; nil while it can't be added.
    var newGoalText: String? {
        switch newGoalKind {
        case .text:
            let text = newGoal.trimmingCharacters(in: .whitespaces)
            return text.isEmpty ? nil : text
        case .tempo: return newGoalTarget > 0 ? "Clean at \(newGoalTarget) BPM" : nil
        case .streak: return newGoalTarget > 0 ? "\(newGoalTarget) clean in a row" : nil
        case .time: return newGoalTarget > 0 ? "\(newGoalTarget) minutes of practice" : nil
        }
    }

    /// How far today has got toward `goal`'s number: "best today: 88 BPM".
    func progress(of goal: Goal) -> String? {
        guard targets[goal.id] != nil, let measure = Self.measure(goal.kind) else { return nil }
        switch measure {
        case .tempo: return todayTotals.bestCleanTempo.map { "best today: \($0) BPM" }
        case .streak: return "best run today: \(todayTotals.longestCleanRun)"
        case .minutes: return "\(todayTotals.minutes) min so far"
        }
    }

    /// Reads today's practice and checks off the goals it has met. A goal
    /// met stays checked; one checked by hand is left alone.
    func checkGoals(of person: Person, journal: Journal, now: Date) {
        targets = (try? journal.targets(of: goals)) ?? [:]
        let calendar = Calendar.current
        let today = DateInterval(start: calendar.startOfDay(for: now), end: now)
        let sessions = (try? journal.sessions(for: person, in: today)) ?? []
        let reps = sessions.flatMap(\.orderedSteps).flatMap(\.orderedReps).map {
            PracticeProgress.Rep(
                isClean: $0.isClean, isColdRun: $0.isColdRun, tempoBPM: $0.tempoBPM)
        }
        let seconds = sessions.compactMap(\.practicedSeconds).reduce(0, +)
        todayTotals = PracticeProgress.DayTotals(reps: reps, minutes: Int(seconds / 60))
        for goal in goals where !goal.isDone {
            guard let target = targets[goal.id], let measure = Self.measure(goal.kind),
                todayTotals.isMet(measure, target: target)
            else { continue }
            try? journal.setDone(goal, true)
        }
    }
}
