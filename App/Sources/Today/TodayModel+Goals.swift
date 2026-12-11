import Foundation
import Journal
import Library
import Practice

/// Something today's plan works on that a tempo or streak goal can be for.
struct GoalChoice: Hashable {
    let item: PracticeItem
    /// How it reads: "Harbor Road, Verse", "A minor pentatonic, box 1".
    let name: String

    /// Whether it is the song chosen for today, or its part.
    var isSong: Bool {
        switch item {
        case .song, .section: true
        case .scale, .change: false
        }
    }
}

/// A goal PracticeKit suggests, as it reads and what checks it off.
enum SuggestedGoal: Equatable {
    /// A goal in words, ticked off by hand.
    case inWords(String)
    /// `count` clean runs in a row on `item`.
    case cleanStreak(on: PracticeItem, count: Int, text: String)
    /// The method's clean runs in a row on `item` at `bpm` or faster.
    case tempo(on: PracticeItem, bpm: Int, text: String)

    /// How it reads.
    var text: String {
        switch self {
        case .inWords(let text), .cleanStreak(_, _, let text), .tempo(_, _, let text): text
        }
    }

    /// The kind of goal it is kept as.
    var kind: Goal.Kind {
        switch self {
        case .inWords: .text
        case .cleanStreak: .streak
        case .tempo: .tempo
        }
    }

    /// The number that checks it off; nil for a goal in words.
    var target: Int? {
        switch self {
        case .inWords: nil
        case .cleanStreak(_, let count, _): count
        case .tempo(_, let bpm, _): bpm
        }
    }

    /// What its reps are of; nil for a goal in words.
    var item: PracticeItem? {
        switch self {
        case .inWords: nil
        case .cleanStreak(let item, _, _), .tempo(let item, _, _): item
        }
    }
}

/// Goals with a number: how they read, how far today has got, and checking
/// them off once met (docs/design.md, *Today*: tempo, clean streak, time).
/// A tempo or streak goal is for one item, and only its reps count.
extension TodayModel {
    /// What today can work on, each once: what a tempo or streak goal can
    /// be for. The song chosen comes first, as the day's main work; then the
    /// rest in the plan's order. `songs` names the songs.
    func goalChoices(songs: [Song]) -> [GoalChoice] {
        let choices = choices(from: offeredSteps, songs: songs)
        return choices.filter(\.isSong) + choices.filter { !$0.isSong }
    }

    /// What `steps` work on, each once, in their order.
    private func choices(from steps: [PracticeStep], songs: [Song]) -> [GoalChoice] {
        var seen = Set<PracticeItem>()
        let targets = targets(songs: songs)
        // A goal on the review is on what the day's first review plays.
        let review = targets.reviews.first
        return steps.compactMap { step -> GoalChoice? in
            guard
                let item = PracticeItem(
                    step: step.kind,
                    item: step.item(pathScale: targets.pathScale, review: review),
                    songPath: songPath),
                seen.insert(item).inserted,
                let name = step.detail(
                    pathScale: targets.pathScale, review: review, on: today, songs: songs)
            else { return nil }
            return GoalChoice(item: item, name: name)
        }
    }

    /// The suggestion shown when no goal is set: the method's own target,
    /// on the hardest part of the song chosen or, with no song, clean runs
    /// of the first drill the plan has, or before there's a plan, of the
    /// first chosen: the day's scale or chord changes, named as `songs`
    /// name them. None with nothing to drill.
    func suggestedGoal(songs: [Song]) -> SuggestedGoal? {
        guard songPath == nil else {
            return .inWords("Play the hardest part \(rules.cleanToPass) times clean in a row")
        }
        let steps = draft?.steps.map(\.step) ?? focus.drills.map(PracticeStep.drill)
        let planned = choices(from: steps, songs: songs)
        guard let drill = planned.first(where: { !$0.isSong }) else { return nil }
        return .cleanStreak(
            on: drill.item, count: rules.cleanToPass,
            text: "Play \(drill.name), \(rules.cleanToPass) times clean in a row")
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
            guard let target = newGoalTarget, target > 0, let name = newGoalFor?.name else {
                return nil
            }
            return "\(name): \(rules.cleanToPass) clean in a row at \(target) BPM"
        case .streak:
            guard let target = newGoalTarget, target > 0, let name = newGoalFor?.name else {
                return nil
            }
            return "\(name): \(target) clean in a row"
        case .time:
            guard let target = newGoalTarget, target > 0 else { return nil }
            return "\(target) minutes of practice"
        }
    }

    /// How far today has got toward `goal`'s number: "best run today: 3
    /// of 5", clean in a row on its item (at its tempo or faster for a
    /// tempo goal), or minutes practiced; for a teacher's goal running
    /// longer, since the day it was taken in: "best run so far: 3 of 5".
    func progress(of goal: Goal) -> String? {
        guard let target = targets[goal.id], let measure = Self.measure(goal.kind) else {
            return nil
        }
        let totals = totals(for: goal)
        let since = totals.isToday ? "today" : "so far"
        switch measure {
        case .minutes: return "\(totals.practice.minutes) min so far"
        case .tempo, .streak:
            guard let item = goalItems[goal.id] else { return nil }
            let needed = measure == .tempo ? rules.cleanToPass : target
            let run = totals.practice.longestCleanRun(
                on: item, atLeast: measure == .tempo ? target : nil)
            return "best run \(since): \(min(run, needed)) of \(needed)"
        }
    }

    /// The day a teacher's `goal` is due by, when it runs longer than a
    /// day: "By Dec 18".
    func dueDay(of goal: Goal) -> String? {
        guard case .until(_, let due) = goalDays[goal.id] else { return nil }
        return "By \(due.formatted(.dateTime.month(.abbreviated).day()))"
    }

    /// The practice `goal` is measured by: today's, or since its first
    /// day for a teacher's goal taken in before today.
    private func totals(for goal: Goal) -> (practice: PracticeProgress.DayTotals, isToday: Bool) {
        guard let first = goalDays[goal.id]?.first, let since = practiceSince[first] else {
            return (todayTotals, true)
        }
        return (since, false)
    }

    /// Reads today's practice, and each goal's since its first day, and
    /// checks off the goals it has met. A goal met stays checked; one
    /// checked by hand is left alone.
    func checkGoals(of person: Person, journal: Journal, now: Date) throws {
        targets = try journal.targets(of: goals)
        goalItems = try journal.items(of: goals).compactMapValues(PracticeItem.init(key:))
        goalDays = try journal.days(of: goals)
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: now)
        todayTotals = try Self.practice(of: person, in: journal, from: startOfToday, to: now)
        practiceSince = [:]
        for first in Set(goalDays.values.map(\.first)) where first < startOfToday {
            practiceSince[first] = try Self.practice(of: person, in: journal, from: first, to: now)
        }
        for goal in goals where !goal.isDone {
            guard let target = targets[goal.id], let measure = Self.measure(goal.kind),
                totals(for: goal).practice.isMet(
                    measure, target: target, on: goalItems[goal.id],
                    cleanToPass: rules.cleanToPass)
            else { continue }
            problems.attempt(.notSaved("the change to your goal", of: goal.id)) {
                try journal.setDone(goal, true)
            }
        }
    }

    /// `person`'s practice from `start` to `end`, as goals measure it.
    private static func practice(
        of person: Person, in journal: Journal, from start: Date, to end: Date
    ) throws -> PracticeProgress.DayTotals {
        let sessions = try journal.sessions(
            for: person, in: DateInterval(start: start, end: max(start, end)))
        let steps = try sessions.flatMap { try journal.itemReps(of: $0) }.map { item, reps in
            PracticeProgress.ItemReps(
                item: item,
                reps: reps.map {
                    PracticeProgress.Rep(
                        isClean: $0.isClean, isColdRun: $0.isColdRun, tempoBPM: $0.tempoBPM)
                })
        }
        let seconds = sessions.compactMap(\.practicedSeconds).reduce(0, +)
        return PracticeProgress.DayTotals(steps: steps, minutes: Int(seconds / 60))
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
            refreshIfShowing(person)
        }
        newGoal = ""
        newGoalTarget = nil
    }

    /// Adds a goal PracticeKit suggested, with one click: on an item, one
    /// its reps check off. Nothing when it is already today's.
    func addSuggested(_ goal: SuggestedGoal, for person: Person?) {
        guard let journal, let person, !goals.contains(where: { $0.text == goal.text }) else {
            return
        }
        let day = Date.now
        problems.attempt(.notSaved("your goal")) { [self] in
            try journal.addGoal(
                goal.text, kind: goal.kind, target: goal.target, item: goal.item?.key,
                source: .suggested, for: person, on: day)
            refreshIfShowing(person)
        }
    }

    /// The tempo "Not moving yet" suggests looping the hardest bars at, on
    /// a song of `fullSpeed` BPM: a share of it under the tempo stuck at.
    func rebuildBPM(fullSpeed: Int?) -> Int? {
        stuckTempo.map { max(1, $0.bpm - rules.tempoDown(forFullSpeed: fullSpeed)) }
    }

    /// What "Not moving yet" suggests as today's goal, on the song `name`
    /// of `fullSpeed` BPM: clean runs of the part stuck at the tempo to
    /// rebuild from, or with no tempo, slowing down by a share of it. The
    /// runs are of the whole song or section, which its reps check off; a
    /// loop's, the card's advice before them, don't count toward it.
    func rebuildGoal(song name: String, fullSpeed: Int?) -> SuggestedGoal {
        guard let songPath, let stuckTempo, let bpm = rebuildBPM(fullSpeed: fullSpeed) else {
            let down = rules.tempoDown(forFullSpeed: fullSpeed)
            return .inWords("Slow down \(down) BPM and loop the hardest bars")
        }
        let item =
            stuckTempo.section.map { PracticeItem.section(id: $0.id) } ?? .song(path: songPath)
        let part = stuckTempo.section.map { "\(name), \($0.name)" } ?? name
        let whole = stuckTempo.section.map { "the whole \($0.name)" } ?? "the whole song"
        return .tempo(
            on: item, bpm: bpm,
            text: "\(part): \(rules.cleanToPass) clean in a row at \(bpm) BPM, \(whole)")
    }

    /// Ticks `goal` off, or back on. The new state is fixed now, so trying
    /// again never undoes it.
    func toggle(_ goal: Goal, for person: Person?) {
        guard let journal, let person else { return }
        let isDone = !goal.isDone
        problems.attempt(.notSaved("the change to your goal", of: goal.id)) { [self] in
            try journal.setDone(goal, isDone)
            refreshIfShowing(person)
        }
    }

    func remove(_ goal: Goal, for person: Person?) {
        guard let journal, let person else { return }
        problems.attempt(.couldNot("remove your goal")) { [self] in
            try journal.remove(goal)
            refreshIfShowing(person)
        }
    }
}
