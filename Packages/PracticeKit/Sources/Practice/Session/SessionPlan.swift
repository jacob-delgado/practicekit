import Foundation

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
public struct PlannedStep: Hashable, Sendable, Identifiable {
    /// Its identity, kept as the plan is edited.
    public let id: UUID
    /// What the step is.
    public let step: PracticeStep
    /// Its planned length in whole minutes.
    public internal(set) var minutes: Int

    /// `step` for `minutes`.
    public init(_ step: PracticeStep, minutes: Int, id: UUID = UUID()) {
        self.id = id
        self.step = step
        self.minutes = minutes
    }

    /// The kind of step.
    public var kind: StepKind { step.kind }
}

/// Suggests a session's steps from what the person chose and how long they
/// have (docs/design.md, *Plan templates by length*). The plan is built
/// from exactly what was chosen, with the method's own steps around it:
/// tuning; and with a song, hearing it first, a review and eyes closed.
/// Long sessions are split evenly by breaks into stretches of at most
/// ``PracticeRules/longestStretchMinutes``. The plan is an
/// intention: going over or under is fine and both are recorded.
public enum SessionPlan {
    /// Why no plan could be suggested.
    public enum Failure: Error, Equatable {
        /// Nothing was chosen to work on.
        case nothingChosen
        /// The session is shorter than any plan.
        case tooShort(minimum: Int)
    }

    /// The shortest session: five minutes, still a practice day.
    public static let shortest = 5
    /// Past this many minutes the method advises a long break instead (60
    /// to 90 minutes of practice, then at least 90 off).
    public static let longest = 90

    /// The steps for `minutes` of practice on `focus`.
    public static func suggest(
        minutes: Int, focus: PracticeFocus, rules: PracticeRules = PracticeRules()
    ) throws(Failure) -> [PlannedStep] {
        guard focus.isChosen else { throw .nothingChosen }
        guard minutes >= shortest else { throw .tooShort(minimum: shortest) }
        let stretch = rules.longestStretchMinutes
        guard minutes > rules.longSessionMinutes, rules.takesBreaks, stretch > 0 else {
            return allocate(steps(of: focus, for: minutes, first: true, last: true), minutes)
        }
        let breaks = max(1, Int((Double(minutes) / Double(stretch)).rounded(.up)) - 1)
        let practice = minutes - breaks * rules.breakMinutes
        let stretches = breaks + 1
        var plan: [PlannedStep] = []
        for index in 0..<stretches {
            let length = practice / stretches + (index < practice % stretches ? 1 : 0)
            let first = index == 0
            let last = index == stretches - 1
            plan += allocate(steps(of: focus, for: length, first: first, last: last), length)
            if !last { plan.append(PlannedStep(.rest, minutes: rules.breakMinutes)) }
        }
        return plan
    }

    /// What "Add a Step" offers for `focus`: the method's steps, the drills
    /// as chosen, and with a song its steps.
    public static func steps(for focus: PracticeFocus) -> [PracticeStep] {
        // A scale or chord changes already chosen is offered as chosen, so a
        // plan never mixes the path's scale with the one chosen.
        let scale = focus.drill(.scale) ?? .scale(.nextOnPath)
        var offered: [PracticeStep] = [.tune, .drill(.warmUp), .drill(scale)]
        if let song = focus.song {
            offered += [.hearIt(song), .song(song)]
        }
        if let changes = focus.drill(.changes) {
            offered.append(.drill(changes))
        } else if focus.song != nil {
            offered.append(.drill(.changes(.fromSong)))
        }
        if let song = focus.song {
            offered += [.review, .eyesClosed(song)]
        }
        return offered + [.rest]
    }

    // MARK: - Building

    /// How long a stretch is, for its weights.
    private enum Length {
        /// 5 minutes or less: the chosen items only.
        case short
        /// 6 to 10 minutes.
        case brief
        /// More: the full method.
        case full

        init(_ minutes: Int) {
            self = minutes <= 5 ? .short : minutes <= 10 ? .brief : .full
        }
    }

    /// One stretch's steps, in the method's order. Tuning and hearing the
    /// song open only the first stretch; review and eyes closed close only
    /// the last; the chosen items come in each (the warm-up only first,
    /// unless it is all that was chosen).
    private static func steps(
        of focus: PracticeFocus, for minutes: Int, first: Bool, last: Bool
    )
        -> [PracticeStep]
    {
        let length = Length(minutes)
        let song = focus.song
        let onlyWarmUp = song == nil && focus.drills == [.warmUp]
        var steps: [PracticeStep] = []
        if length != .short, first { steps.append(.tune) }
        if let song, length != .short, first { steps.append(.hearIt(song)) }
        if let warmUp = focus.drill(.warmUp), first || onlyWarmUp { steps.append(.drill(warmUp)) }
        if let scale = focus.drill(.scale) { steps.append(.drill(scale)) }
        if let song { steps.append(.song(song)) }
        if let changes = focus.drill(.changes) { steps.append(.drill(changes)) }
        if song != nil, length == .full, last { steps.append(.review) }
        if let song, length != .short, last { steps.append(.eyesClosed(song)) }
        return steps
    }

    /// `steps` given `minutes`: each at least one, the rest by weight,
    /// rounded so they add up exactly (largest remainder, ties to the more
    /// important step). With more steps than minutes, the method's own
    /// steps go first; a chosen item never does.
    private static func allocate(_ planned: [PracticeStep], _ minutes: Int) -> [PlannedStep] {
        var steps = planned
        for kind in [StepKind.hearIt, .eyesClosed, .review, .tune] where steps.count > minutes {
            steps.removeAll { $0.kind == kind }
        }
        let length = Length(minutes)
        let weights = steps.map { weight(of: $0.kind, length) }
        let total = weights.reduce(0, +)
        let spare = max(0, minutes - steps.count)
        let exact = weights.map { total > 0 ? Double(spare) * $0 / total : 0 }
        var whole = exact.map { Int($0.rounded(.down)) }
        let order = steps.indices.sorted { left, right in
            let leftRest = exact[left] - Double(whole[left])
            let rightRest = exact[right] - Double(whole[right])
            if leftRest != rightRest { return leftRest > rightRest }
            return priority(steps[left].kind) < priority(steps[right].kind)
        }
        for index in order.prefix(spare - whole.reduce(0, +)) { whole[index] += 1 }
        return zip(steps, whole).map { PlannedStep($0, minutes: $1 + 1) }
    }

    /// Each step's share of the spare minutes by the stretch's length;
    /// a step not listed has 1.
    private static let weights: [Length: [StepKind: Double]] = [
        .short: [.song: 3, .scale: 2, .chordChanges: 2],
        .brief: [.song: 5, .scale: 3, .chordChanges: 3, .warmUp: 2],
        .full: [
            .song: 6, .chordChanges: 4, .review: 4, .warmUp: 3, .scale: 3, .tune: 2,
            .eyesClosed: 2,
        ],
    ]

    private static func weight(of kind: StepKind, _ length: Length) -> Double {
        weights[length]?[kind] ?? 1
    }

    /// Which step a spare minute goes to first.
    private static func priority(_ kind: StepKind) -> Int {
        [
            StepKind.song, .scale, .chordChanges, .warmUp, .review, .eyesClosed, .hearIt, .tune,
            .rest,
        ]
        .firstIndex(of: kind) ?? 99
    }
}
