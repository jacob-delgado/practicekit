/// The step of the method a session's step played (docs/design.md,
/// *Today*): what the journal keeps of it, by its raw value. The session
/// shows several as one kind of step (``kind``): a cold run is a song
/// step, and so is putting the song back together.
public enum MethodStep: String, CaseIterable, Sendable, Codable {
    /// Tune the guitar.
    case tune
    /// Listen to the song or a part before playing it.
    case hearIt
    /// The day's first run of the song or a part, unwarmed.
    case coldRun
    /// The song or a part being learned.
    case song
    /// The whole song, start to finish, closing a long day.
    case putBackTogether
    /// The part of the song missed most that day.
    case partMissedMost
    /// A song learned before, played once through.
    case review
    /// The song or a part played without looking.
    case eyesClosed
    /// The day's finger exercise from the weekly rotation.
    case warmUp
    /// A scale.
    case scale
    /// A scale played from memory, then in phrases.
    case scaleFromMemory
    /// One-minute chord changes.
    case chordChanges
    /// Off the guitar.
    case rest

    /// The kind of step it is shown as.
    public var kind: StepKind {
        switch self {
        case .tune: .tune
        case .hearIt: .hearIt
        case .coldRun, .song, .putBackTogether, .partMissedMost: .song
        case .review: .review
        case .eyesClosed: .eyesClosed
        case .warmUp: .warmUp
        case .scale, .scaleFromMemory: .scale
        case .chordChanges: .chordChanges
        case .rest: .rest
        }
    }
}
