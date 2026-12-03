import Foundation
import Journal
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
    var songPath: String?
    var newGoal = ""
    private(set) var goals: [Goal] = []
    private(set) var week: [Date] = []
    private(set) var practicedDays: Set<Date> = []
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
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: now) else { return }
        week = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: interval.start) }
        practicedDays = (try? journal.practiceDays(for: person, in: interval)) ?? []
    }

    func addGoal(for person: Person?) {
        let text = newGoal.trimmingCharacters(in: .whitespaces)
        guard let journal, let person, !text.isEmpty else { return }
        try? journal.addGoal(text, kind: .text, source: .person, for: person, on: .now)
        newGoal = ""
        refresh(for: person)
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
