/// Whose the metronome's click is, so what ends one stops only its own:
/// a session step's, which it started at its tempo and the steps' end
/// stops, or else the person's. Either can be lent to a sound that clicks
/// the beat itself, stopped until the sound gives it back.
public enum MetronomeOwner: Equatable, Sendable {
    /// Who has the click.
    public enum Whose: Equatable, Sendable {
        /// The person, who started it, or left it as it was.
        case person
        /// A session step, which started it at its tempo.
        case step
    }

    /// Theirs, clicking or stopped as it was left.
    case kept(Whose)
    /// Theirs, stopped for a sound that clicks the beat itself, to start
    /// again as the sound gives it back.
    case lent(Whose)

    /// Whether a sound has it, to give back.
    public var isLent: Bool {
        if case .lent = self { true } else { false }
    }

    /// Whether a step started the click, for the steps' end to stop it
    /// (``ClickOwners/stepsEnded(started:)``), lent or not.
    public var startedByAStep: ClickHandOff.StepClick {
        whose == .step ? .metronome : .none
    }

    /// Lent to a sound that clicks the beat itself, still theirs.
    public func lent() -> MetronomeOwner {
        .lent(whose)
    }

    /// No longer lent, still theirs: started or stopped by anything,
    /// given back by the sound, or kept stopped as someone else is chosen.
    public func takenBack() -> MetronomeOwner {
        .kept(whose)
    }

    /// A session step with a tempo of its own began, starting `started`:
    /// the step's if it started the metronome, a lent click taken back as
    /// it did; otherwise whose it was, so a later step keeps what an
    /// earlier one started.
    public func stepBegan(started: ClickHandOff.StepClick) -> MetronomeOwner {
        started == .metronome ? .kept(.step) : self
    }

    /// The steps with a tempo of their own ended, having stopped a click
    /// one started: the person's from now, none lent, as a step's lent
    /// click ends with it.
    public func stepsEnded() -> MetronomeOwner {
        .kept(.person)
    }

    /// Who has it, lent or not.
    private var whose: Whose {
        switch self {
        case .kept(let whose), .lent(let whose): whose
        }
    }
}
