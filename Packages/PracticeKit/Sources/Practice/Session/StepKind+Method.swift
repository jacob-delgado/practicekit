import PracticeVocabulary

extension StepKind {
    /// Whether the coach counts reps in this step.
    public var countsReps: Bool {
        switch self {
        case .tune, .hearIt, .rest: false
        default: true
        }
    }

    /// What the journal says of a kept step of this kind with no run
    /// marked or minute timed in it, by the `seconds` it took, pauses
    /// left out: nil where its time isn't kept, for a step cut short by
    /// a stop or passed through. It claims no more than that: a step
    /// that counts runs, left within a minute, "not played", as Session
    /// Saved says of a cold run (skipped, as for a song that couldn't
    /// play); kept longer, "4 min, no runs marked", as a warm-up or a
    /// scale is often played without a mark; its time not kept, "no
    /// runs marked". A listen or a break left within a minute,
    /// "skipped"; else "done", which being there does. Tune, never
    /// paced, "done".
    public func lineWithNothingMarked(inSeconds seconds: Double?) -> String {
        let minute: Double = 60
        guard self != .tune else { return "done" }
        guard countsReps else {
            guard let seconds, seconds < minute else { return "done" }
            return "skipped"
        }
        guard let seconds else { return "no runs marked" }
        guard seconds >= minute else { return "not played" }
        return "\(Int((seconds / minute).rounded())) min, no runs marked"
    }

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
