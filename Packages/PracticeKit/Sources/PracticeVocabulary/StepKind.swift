/// What a step of a guided session is for: how the session shows a step
/// of the method (``MethodStep/kind``) and how Progress and a report
/// group them.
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
}
