import Foundation

/// What a plan for today is suggested from; the same again keeps the plan
/// as is. It holds when the guitar was tuned, not whether that was within
/// the hour: the hour passing alone doesn't replace a plan and its edits.
public struct PlanInputs: Equatable, Sendable {
    /// What to work on.
    public let focus: PracticeFocus
    /// The day's minutes.
    public let minutes: Int
    /// Which sitting of the day the plan is for.
    public let sitting: Sitting
    /// Whether the song was played in an earlier sitting today.
    public let songToday: SessionPlan.SongToday
    /// When the guitar was last tuned with the tuner the app opens on.
    public let launchTunedAt: Date?
    /// The method's numbers.
    public let rules: PracticeRules

    /// A plan for `focus` over a day of `minutes`, for its `sitting`, the
    /// song played today or not (`songToday`), the guitar tuned at
    /// `launchTunedAt`, under `rules`.
    public init(
        focus: PracticeFocus, minutes: Int, sitting: Sitting, songToday: SessionPlan.SongToday,
        launchTunedAt: Date?, rules: PracticeRules
    ) {
        self.focus = focus
        self.minutes = minutes
        self.sitting = sitting
        self.songToday = songToday
        self.launchTunedAt = launchTunedAt
        self.rules = rules
    }
}

/// What a plan is fit to as it comes in, for the same inputs: whether the
/// guitar was tuned within the hour, and how long each review's run
/// through takes, read after the plan from the songs' files.
public struct PlanFit: Equatable, Sendable {
    /// Whether the plan opens by tuning.
    public let tuning: SessionPlan.Tuning
    /// How long each review's run through takes, in the order the reviews
    /// play, once read.
    public let reviewLengths: [RunThroughLength?]

    /// A plan fit to `tuning` and `reviewLengths`.
    public init(tuning: SessionPlan.Tuning, reviewLengths: [RunThroughLength?]) {
        self.tuning = tuning
        self.reviewLengths = reviewLengths
    }
}

/// Today's plan (docs/design.md, *Today*): waiting, with what is still
/// missing, or shown, as the person edits it, with what it was suggested
/// for and fit to.
///
/// Driven by events, never refusing: ``replanned(for:fit:isEditing:)``
/// takes the plan as it stands and returns the next for its inputs, the
/// same one, edits and all, when nothing calls for another; never rebuilt
/// from the inputs alone, which would drop the person's edits.
public enum TodayPlan: Equatable, Sendable {
    /// Why there is no plan yet.
    public enum Waiting: Equatable, Sendable {
        /// Nothing to work on, or no length, chosen yet.
        case chooseFirst
        /// The length chosen is shorter than any plan.
        case tooShort(minimum: Int)

        /// What is still missing, in a sentence.
        public var sentence: String {
            switch self {
            case .chooseFirst:
                "Choose what to work on and how long, and your plan appears here."
            case .tooShort(let minimum): "A session is at least \(minimum) minutes."
            }
        }
    }

    /// No plan yet.
    case waiting(Waiting)
    /// The plan, suggested for `for` and fit to `fit`, as the person edits
    /// it.
    case shown(PlanDraft, for: PlanInputs, fit: PlanFit)

    /// The plan to approve, once there is one.
    public var draft: PlanDraft? {
        if case .shown(let draft, _, _) = self { draft } else { nil }
    }

    /// The plan for `inputs`, nil while nothing to work on or no length is
    /// chosen, fit to `fit`, while Edit Plan is open (`isEditing`) or not.
    /// The same inputs keep the plan and the person's edits; a new `fit`
    /// (the hour after tuning passing, a review's length read late)
    /// suggests it again only while it is as suggested and not open in
    /// Edit Plan, whose edits the plan as suggested doesn't show yet.
    /// Other inputs suggest a plan afresh.
    public func replanned(for inputs: PlanInputs?, fit: PlanFit, isEditing: Bool) -> TodayPlan {
        guard let inputs else { return .waiting(.chooseFirst) }
        if case .shown(let draft, let planned, let plannedFit) = self, inputs == planned {
            let refits = !draft.isEdited && !isEditing && fit != plannedFit
            guard refits else { return self }
        }
        return Self.suggested(for: inputs, fit: fit)
    }

    /// The plan with the person's `edited` steps, while it still shows the
    /// plan they edited; edits to one a new choice has since replaced are
    /// dropped.
    public func keeping(_ edited: PlanDraft) -> TodayPlan {
        guard case .shown(let draft, let inputs, let fit) = self,
            draft.suggested == edited.suggested
        else { return self }
        return .shown(edited, for: inputs, fit: fit)
    }

    /// The plan back as suggested.
    public func reset() -> TodayPlan {
        guard case .shown(var draft, let inputs, let fit) = self else { return self }
        draft.reset()
        return .shown(draft, for: inputs, fit: fit)
    }

    /// The plan suggested for `inputs`, fit to `fit`.
    private static func suggested(for inputs: PlanInputs, fit: PlanFit) -> TodayPlan {
        do {
            let steps = try SessionPlan.suggest(
                minutes: inputs.sitting.plannedMinutes(ofDay: inputs.minutes),
                focus: inputs.focus, rules: inputs.rules, songToday: inputs.songToday,
                tuning: fit.tuning, reviewLengths: fit.reviewLengths)
            return .shown(PlanDraft(suggested: steps), for: inputs, fit: fit)
        } catch {
            switch error {
            case .nothingChosen: return .waiting(.chooseFirst)
            case .tooShort(let minimum): return .waiting(.tooShort(minimum: minimum))
            }
        }
    }
}
