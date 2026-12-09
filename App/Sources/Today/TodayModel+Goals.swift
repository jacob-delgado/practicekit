import Foundation
import Journal
import Library
import Practice

/// Something today's plan works on that a tempo or streak goal can be for.
struct GoalChoice: Hashable {
    let item: PracticeItem
    /// How it reads: "Harbor Road, Verse", "A minor pentatonic, position 1".
    let name: String

    /// Whether it is the song chosen for today, or its part.
    var isSong: Bool {
        switch item {
        case .song, .section: true
        case .scale, .change: false
        }
    }
}

/// A goal PracticeKit suggests: how it reads, and the drill whose clean
/// run in a row it counts; no drill for a goal in words.
struct SuggestedGoal: Equatable {
    let text: String
    let drill: PracticeItem?
}

/// Goals with a number: how they read, how far today has got, and checking
/// them off once met (docs/design.md, *Today*: tempo, clean streak, time).
/// A tempo or streak goal is for one item, and only its reps count.
extension TodayModel {
    /// What today can work on, each once: what a tempo or streak goal can
    /// be for. The song chosen comes first, as the day's main work; then the
    /// rest in the plan's order. `songs` names the songs.
    func goalChoices(songs: [Song]) -> [GoalChoice] {
        var seen = Set<PracticeItem>()
        let targets = targets(songs: songs)
        let choices = offeredSteps.compactMap { step -> GoalChoice? in
            guard
                let item = PracticeItem(
                    step: step.kind, item: step.item(targets: targets), songPath: songPath),
                seen.insert(item).inserted,
                let name = step.detail(targets: targets, on: today, songs: songs)
            else { return nil }
            return GoalChoice(item: item, name: name)
        }
        return choices.filter(\.isSong) + choices.filter { !$0.isSong }
    }

    /// The suggestion shown when no goal is set: the method's own target,
    /// on the hardest part of the song chosen or, with no song, a clean
    /// run of the first drill `songs` would name: the day's scale or chord
    /// changes. None with nothing to drill.
    func suggestedGoal(songs: [Song]) -> SuggestedGoal? {
        guard songPath == nil else {
            return SuggestedGoal(
                text: "Play the hardest part \(rules.cleanToPass) times clean in a row", drill: nil)
        }
        guard let drill = goalChoices(songs: songs).first(where: { !$0.isSong }) else {
            return nil
        }
        return SuggestedGoal(
            text: "\(drill.name): \(rules.cleanToPass) clean in a row", drill: drill.item)
    }

    /// Keeps the new goal's item among `choices`, the first when it isn't.
    func keepGoalChoice(in choices: [GoalChoice]) {
        if newGoalFor.map(choices.contains) != true { newGoalFor = choices.first }
    }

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
        case .tempo:
            guard newGoalTarget > 0, let name = newGoalFor?.name else { return nil }
            return "\(name): \(rules.cleanToPass) clean in a row at \(newGoalTarget) BPM"
        case .streak:
            guard newGoalTarget > 0, let name = newGoalFor?.name else { return nil }
            return "\(name): \(newGoalTarget) clean in a row"
        case .time: return newGoalTarget > 0 ? "\(newGoalTarget) minutes of practice" : nil
        }
    }

    /// How far today has got toward `goal`'s number: "best run today: 3
    /// of 5", clean in a row on its item (at its tempo or faster for a
    /// tempo goal), or minutes practiced.
    func progress(of goal: Goal) -> String? {
        guard let target = targets[goal.id], let measure = Self.measure(goal.kind) else {
            return nil
        }
        switch measure {
        case .minutes: return "\(todayTotals.minutes) min so far"
        case .tempo, .streak:
            guard let item = goalItems[goal.id] else { return nil }
            let needed = measure == .tempo ? rules.cleanToPass : target
            let run = todayTotals.longestCleanRun(
                on: item, atLeast: measure == .tempo ? target : nil)
            return "best run today: \(min(run, needed)) of \(needed)"
        }
    }

    /// Reads today's practice and checks off the goals it has met. A goal
    /// met stays checked; one checked by hand is left alone.
    func checkGoals(of person: Person, journal: Journal, now: Date) throws {
        targets = try journal.targets(of: goals)
        goalItems = try journal.items(of: goals).compactMapValues(PracticeItem.init(key:))
        let calendar = Calendar.current
        let today = DateInterval(start: calendar.startOfDay(for: now), end: now)
        let sessions = try journal.sessions(for: person, in: today)
        let steps = try sessions.flatMap { try journal.itemReps(of: $0) }.map { item, reps in
            PracticeProgress.ItemReps(
                item: item,
                reps: reps.map {
                    PracticeProgress.Rep(
                        isClean: $0.isClean, isColdRun: $0.isColdRun, tempoBPM: $0.tempoBPM)
                })
        }
        let seconds = sessions.compactMap(\.practicedSeconds).reduce(0, +)
        todayTotals = PracticeProgress.DayTotals(steps: steps, minutes: Int(seconds / 60))
        for goal in goals where !goal.isDone {
            guard let target = targets[goal.id], let measure = Self.measure(goal.kind),
                todayTotals.isMet(
                    measure, target: target, on: goalItems[goal.id],
                    cleanToPass: rules.cleanToPass)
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
        let item = kind == .tempo || kind == .streak ? newGoalFor?.item.key : nil
        let day = Date.now
        problems.attempt(.notSaved("your goal")) { [self] in
            try journal.addGoal(
                text, kind: kind, target: target, item: item, source: .person, for: person,
                on: day)
            refresh(for: person)
        }
        newGoal = ""
        newGoalTarget = 0
    }

    /// Adds a goal PracticeKit suggested, with one click: on a drill, a
    /// clean streak its reps check off. Nothing when it is already today's.
    func addSuggested(_ goal: SuggestedGoal, for person: Person?) {
        guard let journal, let person, !goals.contains(where: { $0.text == goal.text }) else {
            return
        }
        let (kind, target): (Goal.Kind, Int?) =
            goal.drill == nil ? (.text, nil) : (.streak, rules.cleanToPass)
        let day = Date.now
        problems.attempt(.notSaved("your goal")) { [self] in
            try journal.addGoal(
                goal.text, kind: kind, target: target, item: goal.drill?.key, source: .suggested,
                for: person, on: day)
            refresh(for: person)
        }
    }

    /// What "Not moving yet" suggests as today's goal, on a song of
    /// `fullSpeed` BPM: slowing down by a share of it.
    func rebuildGoal(fullSpeed: Int?) -> SuggestedGoal {
        let down = rules.tempoDown(forFullSpeed: fullSpeed)
        return SuggestedGoal(
            text: "Rebuild: slow down \(down) BPM and loop a smaller part", drill: nil)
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
