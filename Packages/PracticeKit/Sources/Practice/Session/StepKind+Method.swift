import PracticeVocabulary

extension StepKind {
    /// Whether the coach counts reps in this step.
    public var countsReps: Bool {
        switch self {
        case .tune, .hearIt, .rest: false
        default: true
        }
    }

    /// What the journal says of a kept step of this kind with nothing
    /// played or timed in it: "not played" where the coach counts runs,
    /// as Session Saved says of a cold run, since the step may have been
    /// skipped because its song couldn't play; "done" where it counts
    /// none (Tune, Hear it first, a break), which being there does.
    public var lineWithNothingPlayed: String { countsReps ? "not played" : "done" }

    /// Whether the step starts with a cold run: one unwarmed try first.
    public var startsWithColdRun: Bool { self == .song }

    /// Whether the step's runs of the session's song are charted, as the
    /// journal charts them: a review's aren't, as it plays something
    /// learned before.
    public var chartsRuns: Bool {
        switch self {
        case .song, .eyesClosed: true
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
