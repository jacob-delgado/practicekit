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
