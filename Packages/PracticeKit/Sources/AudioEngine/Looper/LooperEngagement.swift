/// Whether the looper is in the rig's engine. Its clock runs only while
/// the rig plays, so whether it plays or waits is the rig's to say and is
/// never kept here: in the rig and the rig playing, it plays; in the rig
/// and the rig stopped, it waits, its layers kept.
///
/// A layer armed or being recorded as the rig stops is left out: the rig
/// tells the looper as it stops its engine, and ``LoopTrack`` leaves the
/// layer out on its first block after the engine runs again, before it
/// records any more. Following the rig here only says so.
public enum LooperEngagement: Equatable, Sendable {
    /// Out of the rig, with no layers.
    case off
    /// In the rig, its layers kept; `droppedLayer` says whether the rig,
    /// as it last stopped, left out a layer armed or being recorded, and
    /// `rigStopsSeen` how many times the rig had stopped by then, so a
    /// stop the looper didn't see before the rig played again still
    /// counts.
    case engaged(droppedLayer: Bool, rigStopsSeen: Int)

    /// Why the looper can't start or stop.
    public enum Refusal: Error, Equatable, Sendable {
        /// It is in the rig already.
        case alreadyOn
        /// The rig isn't playing: nothing would keep the loop's time.
        case rigNotPlaying
        /// It is out of the rig already.
        case alreadyOff
    }

    /// What the rig, as the looper looks at it, asks of it.
    public enum RigFollowing: Equatable, Sendable {
        /// Nothing: out of the rig, or the rig as it was.
        case unchanged
        /// The rig plays again: the looper plays on from where it waited.
        case plays
        /// The rig stopped, once or more since the looper last looked: it
        /// waited, leaving out the layer armed or being recorded then, if
        /// `droppedLayer`, and plays on at once if `playsAgain`, the rig
        /// started again before it looked.
        case stopped(droppedLayer: Bool, playsAgain: Bool)
    }

    /// Whether it is in the rig, playing or waiting.
    public var isOn: Bool { self != .off }

    /// The looper goes into a rig that plays, which has stopped
    /// `rigStops` times so far; one that doesn't, or a looper in it
    /// already, refuses.
    public mutating func start(rigPlaying: Bool, rigStops: Int) throws(Refusal) {
        guard self == .off else { throw .alreadyOn }
        guard rigPlaying else { throw .rigNotPlaying }
        self = .engaged(droppedLayer: false, rigStopsSeen: rigStops)
    }

    /// The looper comes out of the rig, its layers gone.
    public mutating func stop() throws(Refusal) {
        guard isOn else { throw .alreadyOff }
        self = .off
    }

    /// The rig as the looper looks at it: stopped `stops` times so far,
    /// and playing or not, the looper's own reading at `phase`. A stop not
    /// seen yet, its clock stopped with it, leaves out a layer armed or
    /// being recorded, which the guitar no longer reached; the rig playing
    /// again, nothing is left out to show.
    public mutating func followRig(
        stops: Int, playing: Bool, at phase: LoopTrack.Phase
    ) -> RigFollowing {
        guard case .engaged(_, let seen) = self else { return .unchanged }
        guard stops == seen else {
            let dropped = phase == .armed || phase == .recording
            self = .engaged(droppedLayer: dropped && !playing, rigStopsSeen: stops)
            return .stopped(droppedLayer: dropped, playsAgain: playing)
        }
        guard playing else { return .unchanged }
        self = .engaged(droppedLayer: false, rigStopsSeen: seen)
        return .plays
    }
}
