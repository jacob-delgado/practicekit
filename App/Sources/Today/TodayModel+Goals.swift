import Foundation
import Journal
import Library
import Practice
import PracticeVocabulary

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
                let item = step.item(pathScale: targets.pathScale, review: review),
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
    /// first chosen: the day's scale or chord changes. None with nothing
    /// to drill.
    func suggestedGoal(songs: [Song]) -> Goal.Aim? {
        guard songID == nil else {
            return .words("Play the hardest part \(rules.cleanToPass) times clean in a row")
        }
        let steps = draft?.steps.map(\.step) ?? focus.drills.map(PracticeStep.drill)
        let planned = choices(from: steps, songs: songs)
        guard let drill = planned.first(where: { !$0.isSong }) else { return nil }
        return .streak(count: rules.cleanToPass, on: drill.item)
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

    /// What the goal being added aims at; nil while it can't be added.
    var newGoalAim: Goal.Aim? {
        if newGoalKind == .text {
            let words = newGoal.trimmingCharacters(in: .whitespaces)
            return words.isEmpty ? nil : .words(words)
        }
        guard let target = newGoalTarget, target > 0 else { return nil }
        return switch newGoalKind {
        case .text: nil
        case .time: .minutes(target)
        case .tempo: newGoalFor.map { .tempo(bpm: target, on: $0.item) }
        case .streak: newGoalFor.map { .streak(count: target, on: $0.item) }
        }
    }

    /// How `aim` reads, its item named as Today names it among `songs`.
    func said(_ aim: Goal.Aim, songs: [Song]) -> String {
        aim.said(cleanInARow: rules.cleanToPass) { name(of: $0, songs: songs) }
    }

    /// What `item` is called: its song's title among `songs`, its part's
    /// as read (``readGoalParts(in:)``), its scale's or change's.
    private func name(of item: PracticeItem, songs: [Song]) -> String {
        switch item {
        case .song(let song): songs.first { $0.id == song }?.name ?? SongNames.noneKept
        case .section(let id): goalParts[id] ?? Self.partGone
        case .scale(let id): ScaleStep(id: id)?.title ?? "A scale"
        case .change(let id): ChordChange(id: id)?.name ?? "A chord change"
        }
    }

    /// What a goal's part is called once no song in the library has it.
    static let partGone = "A part no longer in its song"

    /// The parts of songs Today's goals and suggestions are on, by
    /// section ID, as they read: "Harbor Road, Verse". The song chosen's
    /// are all there, for a goal about to be added; each other song's
    /// sections are read only until every part wanted is found.
    func readGoalParts(in songs: [Song]) {
        var wanted = goalPartsSource.sections
        var parts: [String: String] = [:]
        let chosen = songs.filter { $0.id == songID }
        for song in chosen + songs.filter({ $0.id != songID }) {
            let isChosen = song.id == songID
            guard isChosen || !wanted.isEmpty else { break }
            for section in SongSections.peek(from: song.folder).all {
                let id = section.id.uuidString
                guard isChosen || wanted.contains(id) else { continue }
                parts[id] = "\(song.name), \(section.name)"
                wanted.remove(id)
            }
        }
        goalParts = parts
    }

    /// What ``readGoalParts(in:)`` reads for: the song chosen, and the
    /// parts the goals and suggestions are on.
    var goalPartsSource: GoalPartsSource {
        let aims = goals.map(\.aim) + suggestions.compactMap(\.aim)
        return GoalPartsSource(
            song: songID,
            sections: Set(
                aims.compactMap { aim in
                    if case .section(let id) = aim.item { id } else { nil }
                }))
    }

    /// How far today has got toward `goal`'s number: "best run today: 3
    /// of 5", clean in a row on its item (at its tempo or faster for a
    /// tempo goal), or minutes practiced; for a teacher's goal running
    /// longer, since the day it was taken in: "best run so far: 3 of 5".
    func progress(of goal: Goal) -> String? {
        let aim = goal.aim
        guard let target = aim.target, let measure = Self.measure(aim.kind) else { return nil }
        let totals = totals(for: goal)
        let since = totals.isToday ? "today" : "so far"
        switch measure {
        case .minutes: return "\(totals.practice.minutes) min so far"
        case .tempo, .streak:
            guard let item = aim.item else { return nil }
            let needed = measure == .tempo ? rules.cleanToPass : target
            let run = totals.practice.longestCleanRun(
                on: item, atLeast: measure == .tempo ? target : nil)
            return "best run \(since): \(min(run, needed)) of \(needed)"
        }
    }

    /// The day a teacher's `goal` is due by, when it runs longer than a
    /// day: "By Dec 18".
    func dueDay(of goal: Goal) -> String? {
        guard let due = goal.dueBy?.start(in: .current) else { return nil }
        return "By \(due.formatted(.dateTime.month(.abbreviated).day()))"
    }

    /// The practice `goal` is measured by: today's, or since its first
    /// day for a teacher's goal taken in before today.
    private func totals(for goal: Goal) -> (practice: PracticeProgress.DayTotals, isToday: Bool) {
        guard let since = practiceSince[goal.day] else { return (todayTotals, true) }
        return (since, false)
    }

    /// Reads today's practice, and each goal's since its first day, and
    /// checks off the goals it has met. A goal met stays checked; one
    /// checked by hand is left alone.
    func checkGoals(of person: Person, journal: Journal, now: Date) throws {
        let calendar = Calendar.current
        let today = DayNumber(now, in: calendar)
        todayTotals = try Self.practice(
            of: person, in: journal, from: today.start(in: calendar), to: now)
        practiceSince = [:]
        for first in Set(goals.map(\.day)) where first < today {
            practiceSince[first] = try Self.practice(
                of: person, in: journal, from: first.start(in: calendar), to: now)
        }
        for goal in goals where !goal.isDone {
            let aim = goal.aim
            guard let target = aim.target, let measure = Self.measure(aim.kind),
                totals(for: goal).practice.isMet(
                    measure, target: target, on: aim.item, cleanToPass: rules.cleanToPass)
            else { continue }
            problems.attempt(.notSaved("the change to your goal", of: goal.id)) { [journal] in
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
        let steps = sessions.flatMap { journal.itemReps(of: $0) }.map { item, reps in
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
    func addGoal() {
        guard let person, let aim = newGoalAim else { return }
        let day = Date.now
        problems.attempt(.notSaved("your goal")) { [self] in
            try journal.addGoal(aim, source: .person, for: person, on: day)
            refresh()
        }
        newGoal = ""
        newGoalTarget = nil
    }

    /// Adds a goal PracticeKit suggested, with one click: on an item, one
    /// its reps check off. Nothing when it is already today's.
    func addSuggested(_ aim: Goal.Aim) {
        guard let person, !goals.contains(where: { $0.aim == aim }) else { return }
        let day = Date.now
        problems.attempt(.notSaved("your goal")) { [self] in
            try journal.addGoal(aim, source: .suggested, for: person, on: day)
            refresh()
        }
    }

    /// The tempo "Not moving yet" suggests looping the hardest bars at, on
    /// a song of `fullSpeed` BPM: a share of it under the tempo stuck at.
    func rebuildBPM(fullSpeed: Int?) -> Int? {
        stuckTempo.map { max(1, $0.bpm - rules.tempoDown(forFullSpeed: fullSpeed)) }
    }

    /// What "Not moving yet" suggests as today's goal, on the song of
    /// `fullSpeed` BPM: clean runs of the part stuck at the tempo to
    /// rebuild from, or with no tempo, slowing down by a share of it. The
    /// runs are of the whole song or section, which its reps check off; a
    /// loop's, the card's advice before them, don't count toward it.
    func rebuildGoal(fullSpeed: Int?) -> Goal.Aim {
        guard let songID, let stuckTempo, let bpm = rebuildBPM(fullSpeed: fullSpeed) else {
            let down = rules.tempoDown(forFullSpeed: fullSpeed)
            return .words("Slow down \(down) BPM and loop the hardest bars")
        }
        let item = stuckTempo.section.map { PracticeItem.section(id: $0.id) } ?? .song(songID)
        return .tempo(bpm: bpm, on: item)
    }

    /// Ticks `goal` off, or back on. The new state is fixed now, so trying
    /// again never undoes it.
    func toggle(_ goal: Goal) {
        let isDone = !goal.isDone
        problems.attempt(.notSaved("the change to your goal", of: goal.id)) { [self] in
            try journal.setDone(goal, isDone)
            refresh()
        }
    }

    func remove(_ goal: Goal) {
        problems.attempt(.couldNot("remove your goal")) { [self] in
            try journal.remove(goal)
            refresh()
        }
    }
}

/// What Today's goal parts are read for (``TodayModel/readGoalParts(in:)``):
/// the song chosen, and the parts its goals and suggestions are on.
struct GoalPartsSource: Equatable {
    let song: SongID?
    let sections: Set<String>
}
