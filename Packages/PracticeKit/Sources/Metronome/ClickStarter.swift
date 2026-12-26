/// What started the metronome playing now, from a bar's first beat,
/// which says whether a run marked in its count-in can have been played:
/// a start some runs are played after counts them in, so none of the run
/// can have been played in its count-in and a mark there is refused; a
/// start that can come just after a run may be followed by its mark.
public enum ClickStarter: Equatable, Sendable {
    /// A session's step, at its tempo, as it began or its tempo moved.
    case step
    /// A lead-in, counting in what starts after it.
    case leadIn
    /// The person: the bar's button, ⌘K or the Metronome window.
    case person
    /// A sound that clicked the beat itself, giving the click back as it
    /// stopped.
    case soundGivingItBack
    /// A song that played on its beats in a step, letting go of the
    /// step's click as it paused.
    case songLettingGo

    /// Whether a run in a session's step is refused in its count-in: the
    /// step's own start or a lead-in, which count in the step's run. Any
    /// other comes in the step's time, maybe just after a run, which a
    /// mark then is for: the person's own start or restart, a sound giving
    /// the click back, or the song pausing.
    public var countsInAStepsRun: Bool {
        switch self {
        case .step, .leadIn: true
        case .person, .soundGivingItBack, .songLettingGo: false
        }
    }

    /// Whether the speed trainer refuses a run in its count-in: outside a
    /// session the person starts the click to play its runs to, so every
    /// start counts one in but a sound giving the click back, which comes
    /// after one, or the song letting it go.
    public var countsInATrainersRun: Bool {
        switch self {
        case .step, .leadIn, .person: true
        case .soundGivingItBack, .songLettingGo: false
        }
    }
}
