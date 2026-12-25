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
    /// marked in it, by what its `time` is known to be
    /// (`SessionStep.timeTaken`) and the seconds it was `planned` for. It
    /// claims no more than that: minutes only of time paced; of a step not
    /// paced, only that it took little, as its span holds its pauses and
    /// any steps between its visits. Little is under a minute, or under
    /// half its plan where that is less, so a one-minute step played most
    /// of the way through was played. A step that counts runs, if it took
    /// little, "not played", as Session Saved says of a cold run (skipped,
    /// as for a song that couldn't play); paced longer, "4 min, no runs
    /// marked", as a warm-up or a scale is often played without a mark;
    /// else "no runs marked". A listen or a break that took little,
    /// "skipped"; else "done", which being there does. Tune, never paced,
    /// "done".
    public func lineWithNothingMarked(in time: KeptStepTime, planned: Double) -> String {
        guard self != .tune else { return "done" }
        let minute: Double = 60
        let tookLittle =
            switch time {
            case .paced(let seconds), .atMost(let seconds): seconds < min(minute, planned / 2)
            case .unknown: false
            }
        guard countsReps else { return tookLittle ? "skipped" : "done" }
        guard !tookLittle else { return "not played" }
        guard case .paced(let seconds) = time else { return "no runs marked" }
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
