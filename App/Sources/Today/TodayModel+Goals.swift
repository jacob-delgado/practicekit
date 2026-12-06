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
    func checkGoals(of person: Person, journal: Journal, now: Date) throws {
        targets = try journal.targets(of: goals)
        let calendar = Calendar.current
        let today = DateInterval(start: calendar.startOfDay(for: now), end: now)
        let sessions = try journal.sessions(for: person, in: today)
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
            problems.attempt(.notSaved("the change to your goal", of: goal.id)) {
                try journal.setDone(goal, true)
            }
        }
    }

    /// Adds the goal being typed. The fields clear either way: a goal that
    /// couldn't be saved is kept for Try Again.
    func addGoal(for person: Person?) {
        guard let journal, let person, let text = newGoalText else { return }
        let kind = newGoalKind
        let target = kind == .text ? nil : newGoalTarget
        let day = Date.now
        problems.attempt(.notSaved("your goal")) { [self] in
            try journal.addGoal(
                text, kind: kind, target: target, source: .person, for: person, on: day)
            refresh(for: person)
        }
        newGoal = ""
        newGoalTarget = 0
    }

    /// Adds a goal PracticeKit suggested, with one click; nothing when it
    /// is already today's.
    func addSuggested(_ text: String, for person: Person?) {
        guard let journal, let person, !goals.contains(where: { $0.text == text }) else { return }
        let day = Date.now
        problems.attempt(.notSaved("your goal")) { [self] in
            try journal.addGoal(text, kind: .text, source: .suggested, for: person, on: day)
            refresh(for: person)
        }
    }

    /// What "Not moving yet" suggests as today's goal.
    var rebuildGoal: String {
        "Rebuild: slow down \(rules.tempoDown) BPM and loop a smaller part"
    }

    /// Ticks `goal` off, or back on. The new state is fixed now, so trying
    /// again never undoes it.
    func toggle(_ goal: Goal, for person: Person?) {
        guard let journal else { return }
        let isDone = !goal.isDone
        problems.attempt(.notSaved("the change to your goal", of: goal.id)) { [self] in
            try journal.setDone(goal, isDone)
            refresh(for: person)
        }
    }

    func remove(_ goal: Goal, for person: Person?) {
        guard let journal else { return }
        problems.attempt(.couldNot("remove your goal")) { [self] in
            try journal.remove(goal)
            refresh(for: person)
        }
    }
}
