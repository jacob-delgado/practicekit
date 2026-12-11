/// Whether the looper is in the rig's engine. Its clock runs only while
/// the rig plays, so whether it plays or waits is the rig's to say and is
/// never kept here: in the rig and the rig playing, it plays; in the rig
/// and the rig stopped, it waits, its layers kept.
///
/// A layer armed or being recorded as the rig stops is left out: the
/// looper's model says so in its control while the rig is stopped, and
/// ``LoopTrack`` applies it on its first block after the rig plays again,
/// before it records any more.
public enum LooperEngagement: Equatable, Sendable {
    /// Out of the rig, with no layers.
    case off
    /// In the rig, its layers kept; `droppedLayer` says whether the rig,
    /// as it last stopped, left out a layer armed or being recorded.
    case engaged(droppedLayer: Bool)

    /// Why the looper can't start or stop.
    public enum Refusal: Error, Equatable, Sendable {
        /// It is in the rig already.
        case alreadyOn
        /// The rig isn't playing: nothing would keep the loop's time.
        case rigNotPlaying
        /// It is out of the rig already.
        case alreadyOff
    }

    /// Whether it is in the rig, playing or waiting.
    public var isOn: Bool { self != .off }

    /// The looper goes into a rig that plays; one that doesn't, or a looper
    /// in it already, refuses.
    public mutating func start(rigPlaying: Bool) throws(Refusal) {
        guard self == .off else { throw .alreadyOn }
        guard rigPlaying else { throw .rigNotPlaying }
        self = .engaged(droppedLayer: false)
    }

    /// The looper comes out of the rig, its layers gone.
    public mutating func stop() throws(Refusal) {
        guard isOn else { throw .alreadyOff }
        self = .off
    }

    /// The rig stopped with the looper's own reading at `phase`, final
    /// now its clock has stopped: a layer armed or being recorded, which
    /// the guitar no longer reaches, is left out. Returns whether the
    /// looper waits, being in the rig.
    public mutating func rigStopped(at phase: LoopTrack.Phase) -> Bool {
        guard isOn else { return false }
        self = .engaged(droppedLayer: phase == .armed || phase == .recording)
        return true
    }

    /// The rig plays again: returns whether the looper plays on from where
    /// it waited, being in the rig.
    public mutating func rigStarted() -> Bool {
        guard isOn else { return false }
        self = .engaged(droppedLayer: false)
        return true
    }
}
