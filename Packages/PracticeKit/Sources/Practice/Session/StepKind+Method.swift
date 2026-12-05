extension StepKind {
    /// Whether the coach counts reps in this step.
    public var countsReps: Bool {
        switch self {
        case .tune, .hearIt, .rest: false
        default: true
        }
    }

    /// Whether the step starts with a cold run: one unwarmed try first.
    public var startsWithColdRun: Bool { self == .song || self == .oneItem }

    /// Whether the step plays the song (so the coach's help can act on its
    /// player).
    public var playsSong: Bool {
        switch self {
        case .hearIt, .song, .oneItem, .review, .eyesClosed: true
        default: false
        }
    }
}
