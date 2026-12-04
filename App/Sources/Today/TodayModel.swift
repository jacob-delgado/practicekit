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
    /// How long the person plans to practice; nothing is preselected.
    var length = PlannedLength.unchosen

    /// The minutes planned, if chosen.
    var minutes: Int? { length.minutes }
    /// The song to work on, by its folder relative to the library.
    var songPath: String? {
        didSet { checkProgress() }
    }
    /// The section of that song to work on, if one was chosen: the session
    /// opens with it looped.
    var section: SongSection?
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

    /// The steps for the chosen minutes.
    var plan: [PlannedStep] {
        minutes.map { SessionPlan.make(minutes: $0, rules: rules) } ?? []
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
        checkProgress(now: now)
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
