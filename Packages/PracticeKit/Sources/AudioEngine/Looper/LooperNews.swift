/// The looper as one reading shows it: what it is doing, and its layers
/// finished.
public struct LooperReading: Equatable, Sendable {
    /// Empty, waiting for its bar, recording or looping.
    public var phase: LoopTrack.Phase
    /// Layers finished.
    public var layers: Int

    /// A reading of the looper at `phase` with `layers` finished.
    public init(phase: LoopTrack.Phase, layers: Int) {
        self.phase = phase
        self.layers = layers
    }
}

/// What the looper says as it moves on, for someone following it by ear
/// with nothing to see: that it began recording, or that a layer finished
/// and it loops, with how many. Undo, Clear and Overdub are the person's
/// own presses, and a layer the rig's stop left out is said with the
/// pause, so none of them is news here; an overdub Undo cancels, which
/// changes no count, the looper's model says as Undo is pressed.
public enum LooperNews: Equatable, Sendable {
    /// It began recording a layer.
    case recording
    /// A layer finished: it loops `layers`.
    case looping(layers: Int)

    /// The news from one reading of the looper, `before`, to the next,
    /// `after`; nil when there is none. A layer finished is news even
    /// when no reading caught it recording.
    public init?(from before: LooperReading, to after: LooperReading) {
        if after.layers > before.layers {
            self = .looping(layers: after.layers)
        } else if after.phase == .recording, before.phase != .recording {
            self = .recording
        } else {
            return nil
        }
    }
}
