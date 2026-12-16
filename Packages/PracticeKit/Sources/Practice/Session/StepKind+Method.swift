import PracticeVocabulary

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

    /// Whether the step's runs of the session's song are charted, as the
    /// journal charts them: a review's aren't, as it plays something
    /// learned before.
    public var chartsRuns: Bool {
        switch self {
        case .song, .oneItem, .eyesClosed: true
        default: false
        }
    }
}

extension StepKind {
    /// The tempo a rep in this step was played at: the song's for a step
    /// that plays it (`songBPM`, at the speed it plays), else the click's
    /// while it runs (`clickBPM`); nil with neither.
    public func repTempo(songBPM: Int?, clickBPM: Int?) -> Int? {
        playsSong ? songBPM : clickBPM
    }
}
