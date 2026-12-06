import Foundation
import Journal
import Library
import Observation
import Practice

/// Today's plan before a session: the song, the length, the goals, and how
/// the week is going.
@MainActor
@Observable
final class TodayModel {
    /// The plan, once there's enough to suggest one: what's still missing
    /// in a sentence, or the suggestion (as the person edits it).
    enum PlanState: Equatable {
        case waiting(String)
        case ready(PlanDraft)
    }

    /// How long the person plans to practice; nothing is preselected.
    var length = PlannedLength.unchosen {
        didSet { replan() }
    }

    /// The minutes planned, if chosen.
    var minutes: Int? { length.minutes }
    /// What to work on: a song (or a part), drills, or both.
    private(set) var focus = PracticeFocus() {
        didSet {
            replan()
            if focus.song?.path != oldValue.song?.path { checkProgress() }
        }
    }
    /// The plan as it stands.
    private(set) var planState = PlanState.waiting(TodayModel.choosePrompt)
    /// Whether the Edit Plan sheet is open.
    var isEditingPlan = false
    /// Whether the two-chord chooser is open: asked for, or chord changes
    /// turned on with no song to take them from.
    var isChoosingChords = false
    /// What a plan is suggested from; the same again keeps the plan as is.
    private struct PlanInputs: Equatable {
        let focus: PracticeFocus
        let minutes: Int
        let rules: PracticeRules
    }
    /// What the plan showing was suggested for.
    @ObservationIgnored private var plannedFor: PlanInputs?
    /// The path's scale for today's scale drill: on day 7 a passed scale
    /// due for review, else the next on the path; what the step will show.
    private(set) var pathScale: ScaleStep?
    /// Whether that scale is a review.
    private(set) var isPathReview = false
    /// The song to work on, by its folder relative to the library.
    var songPath: String? { focus.song?.path }
    /// Whether the chosen song has gone its last practice days without a
    /// pass, so Today suggests dropping back and rebuilding.
    private(set) var isSongStuck = false
    /// Whether that was by its tempo (not faster in its last practice days)
    /// rather than by passes.
    private(set) var isStuckByTempo = false
    private(set) var lessonDays: Set<Date> = []
    /// A reviewer's suggestions waiting for the person's answer.
    private(set) var suggestions: [ReportSuggestion] = []
    private var person: Person?
    var newGoal = ""
    /// The kind of goal being added, and its number for a tempo, streak or
    /// minutes goal.
    var newGoalKind = Goal.Kind.text
    var newGoalTarget = 0
    private(set) var goals: [Goal] = []
    /// The targets of today's goals that have one, by goal.
    var targets: [UUID: Int] = [:]
    /// Today's practice, as the goals measure it.
    var todayTotals = PracticeProgress.DayTotals(reps: [], minutes: 0)
    private(set) var week: [Date] = []
    private(set) var practicedDays: Set<Date> = []
    /// The practiced days that were full (ten minutes or more); the rest of
    /// them were short.
    private(set) var fullDays: Set<Date> = []
    /// The start of today, to tell rest days (past, not practiced) from days
    /// still to come.
    private(set) var today = Date.now
    /// The method with the person's Settings applied (a break or not).
    var rules: PracticeRules { AppSettings.rules }
    private let journal: Journal?
    private let calendar = Calendar.current

    init(journal: Journal?) {
        self.journal = journal
    }

    private static let choosePrompt =
        "Choose what to work on and how long, and your plan appears here."

    /// The plan to approve, once there is one.
    var draft: PlanDraft? {
        if case .ready(let draft) = planState { draft } else { nil }
    }

    /// What Edit Plan can add: the method's steps and what's chosen.
    var offeredSteps: [PracticeStep] { SessionPlan.steps(for: focus) }

    /// Opens Edit Plan, once there's a plan to edit.
    func editPlan() {
        isEditingPlan = draft != nil
    }

    /// Keeps the person's edits to the plan still showing; edits to one a
    /// new choice has since replaced are dropped.
    func keep(_ edited: PlanDraft) {
        guard draft?.suggested == edited.suggested else { return }
        planState = .ready(edited)
    }

    /// Goes back to the plan as suggested.
    func resetPlan() {
        guard var draft else { return }
        draft.reset()
        planState = .ready(draft)
    }

    /// Suggests the plan again for what's chosen now; the method's numbers
    /// (a break or not) included. Edits to the old plan go with it.
    func replan() {
        guard focus.isChosen, let minutes else {
            show(.waiting(Self.choosePrompt), for: nil)
            return
        }
        // The same choices again (a refresh, a goal ticked, the same song
        // chosen) keep the plan and the person's edits to it.
        let inputs = PlanInputs(focus: focus, minutes: minutes, rules: rules)
        guard inputs != plannedFor || draft == nil else { return }
        do {
            let steps = try SessionPlan.suggest(minutes: minutes, focus: focus, rules: rules)
            show(.ready(PlanDraft(suggested: steps)), for: inputs)
        } catch SessionPlan.Failure.tooShort(let minimum) {
            show(.waiting("A session is at least \(minimum) minutes."), for: nil)
        } catch {
            show(.waiting(Self.choosePrompt), for: nil)
        }
    }

    /// Shows a new plan, or why there isn't one. Edit Plan closes: its
    /// edits were to the plan this one replaces.
    private func show(_ state: PlanState, for inputs: PlanInputs?) {
        planState = state
        plannedFor = inputs
        isEditingPlan = false
    }

    /// Works on `path`, or one part of it.
    func chooseSong(_ path: String, part: SongSection? = nil) {
        focus.choose(
            part.map {
                .part(
                    path: path,
                    SongFocus.Part(id: $0.id.uuidString, name: $0.name, seconds: $0.range))
            } ?? .whole(path: path))
    }

    /// Works on no song.
    func clearSong() {
        focus.clearSong()
    }

    /// Turns the drill of `slot` on (its usual choice) or off.
    func setDrill(_ slot: Drill.Slot, on: Bool) {
        guard on else {
            focus.remove(slot)
            return
        }
        let drill: Drill =
            switch slot {
            case .warmUp: .warmUp
            case .scale: .scale(.nextOnPath)
            case .changes: .changes(.fromSong)
            }
        choose(drill)
    }

    /// Chooses `drill`: which scale, or which chord changes. Changes from
    /// the song need a song chosen first; without one, two chords are asked
    /// for instead.
    func choose(_ drill: Drill) {
        do {
            try focus.choose(drill)
        } catch {
            switch error {
            case .needsSong: isChoosingChords = true
            }
        }
    }

    /// Drops a song that can no longer play (deleted, or its stems gone).
    func check(_ songs: [Song]) {
        guard let path = focus.song?.path,
            !songs.contains(where: { $0.relativePath == path && $0.isPlayable })
        else { return }
        focus.clearSong()
    }

    /// What each planned step works on, in words, for the journal.
    func details(of plan: ApprovedPlan, songs: [Song], on day: Date = .now) -> [String?] {
        plan.steps.map { $0.step.detail(pathScale: pathScale, on: day, songs: songs) }
    }

    /// Reloads the goals and week for `person`.
    func refresh(for person: Person?, now: Date = .now) {
        guard let journal, let person else { return }
        goals = (try? journal.goals(for: person, on: now)) ?? []
        checkGoals(of: person, journal: journal, now: now)
        suggestions = (try? journal.pendingSuggestions(for: person)) ?? []
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: now) else { return }
        week = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: interval.start) }
        practicedDays = (try? journal.practiceDays(for: person, in: interval)) ?? []
        fullDays = Set(
            ((try? journal.days(for: person, in: interval)) ?? []).filter { $0.kind == .full }
                .map(\.day))
        today = calendar.startOfDay(for: now)
        lessonDays = (try? journal.lessonDays(for: person, in: interval)) ?? []
        self.person = person
        let passed = ((try? journal.scaleProgress(for: person)) ?? [:])
            .filter { $0.value.passedAt != nil }
        let lastSeen = passed.compactMapValues { $0.reviewedAt ?? $0.passedAt }
        let day = ScalePath.forDay(lastSeen: lastSeen, on: now)
        pathScale = day?.step
        if case .review = day { isPathReview = true } else { isPathReview = false }
        checkProgress(now: now)
        replan()
    }

    /// Works out whether the chosen song is stuck: each recent practice day
    /// with it, oldest first, and whether a song step passed that day.
    private func checkProgress(now: Date = .now) {
        guard let journal, let person, let songPath,
            let start = calendar.date(byAdding: .day, value: -90, to: now),
            let sessions = try? journal.sessions(
                for: person, in: DateInterval(start: start, end: now))
        else {
            isSongStuck = false
            return
        }
        let days = Dictionary(
            grouping: sessions.filter { $0.songPath == songPath },
            by: { calendar.startOfDay(for: $0.startedAt) })
        let order = days.keys.sorted()
        // The design's rule is by tempo; with no tempo recorded, by passes
        let bestByDay = order.map { day in
            (days[day] ?? []).flatMap(\.orderedSteps).flatMap(\.orderedReps)
                .filter(\.isClean).compactMap(\.tempoBPM).max()
        }
        let passedByDay = order.map { day in
            (days[day] ?? []).contains { session in
                session.orderedSteps.contains { step in
                    PracticeProgress.passed(
                        step.orderedReps.filter { !$0.isColdRun }.map(\.isClean), rules: rules)
                }
            }
        }
        let verdict = PracticeProgress.tempo(bestByDay: bestByDay, rules: rules)
        isStuckByTempo = verdict == .notMoving
        switch verdict {
        case .notMoving: isSongStuck = true
        case .moving: isSongStuck = false
        case .unknown:
            isSongStuck = PracticeProgress.isStuck(passedByDay: passedByDay, rules: rules)
        }
    }

    /// Accepts or declines a reviewer's suggestion.
    func answer(_ suggestion: ReportSuggestion, accept: Bool, for person: Person?) {
        guard let journal, let person else { return }
        if accept {
            try? journal.accept(suggestion, for: person)
        } else {
            try? journal.decline(suggestion)
        }
        refresh(for: person)
    }

    func addGoal(for person: Person?) {
        guard let journal, let person, let text = newGoalText else { return }
        let target = newGoalKind == .text ? nil : newGoalTarget
        try? journal.addGoal(
            text, kind: newGoalKind, target: target, source: .person, for: person, on: .now)
        newGoal = ""
        newGoalTarget = 0
        refresh(for: person)
    }

    /// Adds a goal PracticeKit suggested, with one click; nothing when it
    /// is already today's.
    func addSuggested(_ text: String, for person: Person?) {
        guard let journal, let person, !goals.contains(where: { $0.text == text }) else { return }
        _ = try? journal.addGoal(text, kind: .text, source: .suggested, for: person, on: .now)
        refresh(for: person)
    }

    /// What "Not moving yet" suggests as today's goal.
    var rebuildGoal: String {
        "Rebuild: slow down \(rules.tempoDown) BPM and loop a smaller part"
    }

    func toggle(_ goal: Goal, for person: Person?) {
        try? journal?.setDone(goal, !goal.isDone)
        refresh(for: person)
    }

    func remove(_ goal: Goal, for person: Person?) {
        try? journal?.remove(goal)
        refresh(for: person)
    }

    /// The suggestion shown when no goal is set: the method's own target.
    var suggestedGoal: String {
        "Play the hardest part \(rules.cleanToPass) times clean in a row"
    }
}
