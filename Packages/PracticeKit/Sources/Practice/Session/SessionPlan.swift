/// What a step of a guided session is for.
public enum StepKind: String, CaseIterable, Sendable, Codable {
    /// Tune the guitar.
    case tune
    /// Listen to the part before playing it.
    case hearIt
    /// Finger warm-up from the weekly rotation.
    case warmUp
    /// The current scale on the scale path.
    case scale
    /// The song or part being learned.
    case song
    /// One-minute chord changes.
    case chordChanges
    /// Something learned before, played again.
    case review
    /// The item played with eyes closed.
    case eyesClosed
    /// Off the guitar.
    case rest
    /// A short session's single item: five clean in a row.
    case oneItem
}

/// One step of a plan and the minutes it is given.
public struct PlannedStep: Equatable, Sendable {
    /// What the step is.
    public let kind: StepKind
    /// Its planned length in whole minutes.
    public let minutes: Int

    /// A step of `kind` lasting `minutes`.
    public init(_ kind: StepKind, minutes: Int) {
        self.kind = kind
        self.minutes = minutes
    }
}

/// A session's steps, sized to the minutes the person chose (docs/design.md,
/// *Plan templates by length*). The plan is an intention: going over or under
/// is fine and both are recorded.
public enum SessionPlan {
    private static let short: [(StepKind, Double)] = [
        (.tune, 1), (.hearIt, 1), (.warmUp, 2), (.song, 5), (.eyesClosed, 1),
    ]
    private static let full: [(StepKind, Double)] = [
        (.tune, 2), (.hearIt, 1), (.warmUp, 3), (.scale, 3), (.song, 6), (.chordChanges, 4),
        (.review, 4), (.eyesClosed, 2),
    ]
    private static let firstHalf: [(StepKind, Double)] = Array(full.prefix(5))
    private static let secondHalf: [(StepKind, Double)] = [
        (.chordChanges, 4), (.song, 6), (.review, 4), (.eyesClosed, 2),
    ]

    /// The plan for `minutes` of practice.
    public static func make(minutes: Int, rules: PracticeRules = PracticeRules()) -> [PlannedStep] {
        switch minutes {
        case ..<1: []
        case ...5: [PlannedStep(.oneItem, minutes: minutes)]
        case ...10: scale(short, to: minutes)
        case ...30: scale(full, to: minutes)
        case _ where !rules.takesBreaks: scale(full, to: minutes)
        default:
            scale(firstHalf, to: 15) + [PlannedStep(.rest, minutes: rules.breakMinutes)]
                + scale(secondHalf, to: minutes - 15 - rules.breakMinutes)
        }
    }

    /// The weights scaled to `minutes`, rounded to whole minutes that add up
    /// exactly (largest remainder first); a step rounded to nothing is left
    /// out.
    private static func scale(_ weights: [(StepKind, Double)], to minutes: Int) -> [PlannedStep] {
        let total = weights.reduce(0) { $0 + $1.1 }
        let exact = weights.map { Double(minutes) * $0.1 / total }
        var whole = exact.map { Int($0.rounded(.down)) }
        let order = exact.indices.sorted {
            exact[$0] - Double(whole[$0]) > exact[$1] - Double(whole[$1])
        }
        for index in order.prefix(minutes - whole.reduce(0, +)) { whole[index] += 1 }
        return zip(weights, whole).compactMap { weight, minutes in
            minutes > 0 ? PlannedStep(weight.0, minutes: minutes) : nil
        }
    }
}
