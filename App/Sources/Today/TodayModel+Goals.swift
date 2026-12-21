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
    /// The tempo of its song, for a song or a part of one, which a tempo
    /// goal on it is a share of; nil for a scale or a chord change.
    var songTempo: SongTempo?
    /// Its song's name, for a song or a part of one; nil for a drill.
    var songName: String?

    /// What a tempo goal on it is typed in.
    var tempoUnit: TempoGoalUnit { TempoGoalUnit(on: item, songTempo: songTempo) }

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
            let songID = Self.song(of: step, review: review)
            let song = songs.first { $0.id == songID }
            return GoalChoice(item: item, name: name, songTempo: song?.tempo, songName: song?.name)
        }
    }

    /// The song `step` plays: the review's, for a review; nil for a drill.
    private static func song(of step: PracticeStep, review: ReviewTarget?) -> SongID? {
        if case .review = step { return review?.song }
        return step.song?.song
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

    /// What checks `aim` off; nil for words, ticked off by hand.
    static func target(of aim: Goal.Aim) -> PracticeProgress.Target? {
        switch aim {
        case .words: nil
        case .tempo(let tempo, let item): .tempo(tempo, on: item)
        case .streak(let count, let item): .streak(count: count, on: item)
        case .minutes(let minutes): .minutes(minutes)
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
        case .tempo:
            newGoalFor.flatMap { choice in
                choice.tempoUnit.target(target, on: choice.item, songTempo: choice.songTempo)
                    .map { .tempo($0, on: choice.item) }
            }
        case .streak: newGoalFor.map { .streak(count: target, on: $0.item) }
        }
    }

    /// How `aim` reads, its item named as Today names it among `songs`,
    /// a song's tempo read at its song's tempo there.
    func said(_ aim: Goal.Aim, songs: [Song]) -> String {
        aim.said(
            cleanInARow: rules.cleanToPass, naming: { name(of: $0, songs: songs) },
            tempo: { songTempo(of: $0, songs: songs) })
    }

    /// The tempo of `item`'s song among `songs`, for a song or a part of
    /// one; nil for a scale or a chord change, or a song gone.
    private func songTempo(of item: PracticeItem, songs: [Song]) -> SongTempo? {
        let song: SongID? =
            switch item {
            case .song(let song): song
            case .section(let id): goalParts[id]?.song
            case .scale, .change: nil
            }
        return songs.first { $0.id == song }?.tempo
    }

    /// What `item` is called: its song's title among `songs`, its part's
    /// as read (``readGoalParts(in:)``), its scale's or change's.
    private func name(of item: PracticeItem, songs: [Song]) -> String {
        switch item {
        case .song(let song): songs.first { $0.id == song }?.name ?? SongNames.noneKept
        case .section(let id): goalParts[id]?.name ?? Self.partGone
        case .scale(let id): ScaleStep(id: id)?.title ?? "A scale"
        case .change(let id): ChordChange(id: id)?.name ?? "A chord change"
        }
    }

    /// What a goal's part is called while its song isn't in the library.
    static let partGone = "A part of a song not in your library"

    /// The parts of songs Today's goals and suggestions are on, by
    /// section ID, as they read: "Harbor Road, Verse", each as the journal
    /// keeps it now, one removed from its song too. The song chosen's are
    /// all there, for a goal about to be added. A part of a song not among
    /// `songs` isn't.
    func readGoalParts(in songs: [Song]) {
        let source = goalPartsSource
        let titles = Dictionary(
            songs.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let readAgain: @MainActor () -> Void = { [weak self] in self?.readGoalParts(in: songs) }
        let read = problems.read(.notRead("your goals' parts"), readAgain: readAgain) {
            var parts: [SectionID: GoalPart] = [:]
            let kept = try journal.sections(withIDs: source.sections).values.map {
                ($0.song, $0.section)
            }
            let chosen = try source.song.map { song in
                try journal.sections(of: song).all.map { (song, $0) }
            }
            for (song, section) in kept + (chosen ?? []) {
                guard let title = titles[song] else { continue }
                parts[section.id] = GoalPart(
                    name: "\(title), \(section.name)", song: song)
            }
            return parts
        }
        if let read { goalParts = read }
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
        guard let target = Self.target(of: goal.aim) else { return nil }
        let totals = totals(for: goal)
        let since = totals.isToday ? "today" : "so far"
        let (run, needed): (Int, Int)
        switch target {
        case .minutes: return "\(totals.practice.minutes) min so far"
        case .tempo(let tempo, let item):
            (run, needed) = (
                totals.practice.longestCleanRun(on: item, reaching: tempo), rules.cleanToPass
            )
        case .streak(let count, let item):
            (run, needed) = (totals.practice.longestCleanRun(on: item), count)
        }
        return "best run \(since): \(min(run, needed)) of \(needed)"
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
            guard let target = Self.target(of: goal.aim),
                totals(for: goal).practice.isMet(target, cleanToPass: rules.cleanToPass)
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
                        isClean: $0.isClean, isColdRun: $0.isColdRun, tempo: $0.tempo,
                        songTempo: $0.songTempo)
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

    /// How far "Not moving yet" says to slow down a song of `fullSpeed`
    /// BPM: in BPM, or as a share of its full speed while its tempo isn't
    /// known, never a BPM guessed from a typical song.
    func slowDown(fullSpeed: Int?) -> SlowDown {
        fullSpeed.map { .bpm(rules.tempoDown(forFullSpeed: $0)) }
            ?? .shareOfFullSpeed(rules.tempoDownShare)
    }

    /// The tempo "Not moving yet" suggests looping the hardest bars at, on
    /// a song of `fullSpeed` BPM: a share of it under the tempo stuck at.
    func rebuildBPM(fullSpeed: Int?) -> Int? {
        stuckTempo.map { max(1, $0.bpm - rules.tempoDown(forFullSpeed: fullSpeed)) }
    }

    /// What "Not moving yet" suggests as today's goal, on the song at
    /// `songTempo`: clean runs of the part stuck at the tempo to rebuild
    /// from, or with no tempo, slowing down by a share of it. The runs are
    /// of the whole song or section, which its reps check off; a loop's,
    /// the card's advice before them, don't count toward it.
    func rebuildGoal(songTempo: SongTempo?) -> Goal.Aim {
        let fullSpeed = songTempo?.fullSpeedBPM
        guard let songID, let stuckTempo, let bpm = rebuildBPM(fullSpeed: fullSpeed) else {
            return .words(
                "Slow down \(slowDown(fullSpeed: fullSpeed).words) and loop the hardest bars")
        }
        let item = stuckTempo.section.map { PracticeItem.section(id: $0.id) } ?? .song(songID)
        guard let target = TempoTarget.aimed(atBPM: bpm, on: item, songTempo: songTempo) else {
            return .words("Loop the hardest bars at \(bpm) BPM")
        }
        return .tempo(target, on: item)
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

/// A part of a song a goal is on, as Today reads it: "Harbor Road,
/// Verse", and the song it is in.
struct GoalPart: Equatable {
    let name: String
    let song: SongID
}

/// What Today's goal parts are read for (``TodayModel/readGoalParts(in:)``):
/// the song chosen, and the parts its goals and suggestions are on.
struct GoalPartsSource: Equatable {
    let song: SongID?
    let sections: Set<SectionID>
}
