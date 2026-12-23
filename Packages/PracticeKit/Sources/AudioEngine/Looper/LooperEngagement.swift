/// Whether the looper is in the rig's engine. Its clock runs only while
/// the rig plays, so whether it plays or waits is the rig's to say and is
/// never kept here: in the rig and the rig playing, it plays; in the rig
/// and the rig stopped, it waits, its layers kept. Stopped, it is out of
/// the rig with its layers kept, as a hardware looper's Stop keeps its
/// loop, an overdub Stop ended among them: Start plays them on, and Clear
/// lets them go.
///
/// A layer armed or being recorded as the rig stops is left out: the rig
/// tells the looper as it stops its engine, and ``LoopTrack`` leaves the
/// layer out on its first block after the engine runs again, before it
/// records any more. Following the rig here only says so.
public enum LooperEngagement: Equatable, Sendable {
    /// Out of the rig, with no layers.
    case off
    /// Out of the rig, its layers kept for it to go in again.
    case stopped
    /// In the rig, its layers kept; `droppedLayer` says whether the rig,
    /// as it last stopped, left out a layer armed or being recorded, and
    /// `rigStopsSeen` how many times the rig had stopped by then, so a
    /// stop the looper didn't see before the rig played again still
    /// counts.
    case engaged(droppedLayer: Bool, rigStopsSeen: Int)

    /// What Stop keeps.
    public enum Stopping: Equatable, Sendable {
        /// The layers finished, and an overdub being recorded, which ends
        /// where Stop was pressed: `layers` in all.
        case keeps(layers: Int)
        /// Nothing: no layer was finished.
        case keepsNothing
        /// Nothing: the first loop was being recorded, which, its length
        /// unfinished, can't loop.
        case cutFirstLoop
    }

    /// Why the looper can't start, stop or be cleared.
    public enum Refusal: Error, Equatable, Sendable {
        /// It is in the rig already, where its render thread clears it.
        case alreadyOn
        /// The rig isn't playing: nothing would keep the loop's time.
        case rigNotPlaying
        /// It is out of the rig already.
        case alreadyOff
        /// It is off, with no layers to clear.
        case nothingKept
        /// It is stopped, its layers kept: no Clear to undo.
        case keptAlready
    }

    /// What the rig, as the looper looks at it, asks of it.
    public enum RigFollowing: Equatable, Sendable {
        /// Nothing: out of the rig, or the rig as it was.
        case unchanged
        /// The rig plays again: the looper plays on, from the loop's top.
        case plays
        /// The rig stopped, once or more since the looper last looked: it
        /// waited, leaving out the layer armed or being recorded then, if
        /// `droppedLayer`, and plays on at once if `playsAgain`, the rig
        /// started again before it looked.
        case stopped(droppedLayer: Bool, playsAgain: Bool)
    }

    /// Whether it is in the rig, playing or waiting.
    public var isOn: Bool {
        if case .engaged = self { true } else { false }
    }

    /// The looper goes into a rig that plays, which has stopped
    /// `rigStops` times so far, with the layers it kept if it was
    /// stopped; a rig that doesn't play, or a looper in it already,
    /// refuses.
    public mutating func start(rigPlaying: Bool, rigStops: Int) throws(Refusal) {
        guard !isOn else { throw .alreadyOn }
        guard rigPlaying else { throw .rigNotPlaying }
        self = .engaged(droppedLayer: false, rigStopsSeen: rigStops)
    }

    /// Stop takes the looper out of the rig at `phase`, with `layers`
    /// finished: it keeps them, stopped, and an overdub being recorded,
    /// which ends there, as a hardware looper punches out; one armed
    /// recorded nothing. With none finished, it is off, a first loop
    /// being recorded cut short. The rig's own stop is
    /// ``followRig(stops:playing:at:)``'s, which leaves the overdub out.
    public mutating func stop(at phase: LoopTrack.Phase, layers: Int) throws(Refusal) -> Stopping {
        guard isOn else { throw .alreadyOff }
        let kept = phase == .recording && layers > 0 ? layers + 1 : layers
        self = kept > 0 ? .stopped : .off
        if kept > 0 { return .keeps(layers: kept) }
        return phase == .recording ? .cutFirstLoop : .keepsNothing
    }

    /// A stopped looper lets its layers go, and is off. In the rig, its
    /// render thread clears them, and it stays in; off, it has none.
    public mutating func clear() throws(Refusal) {
        switch self {
        case .off: throw .nothingKept
        case .engaged: throw .alreadyOn
        case .stopped: self = .off
        }
    }

    /// Edit › Undo Clear Looper: a looper whose Clear let its layers go
    /// keeps them, stopped, again; one stopped, or in the rig, has none
    /// that went.
    public mutating func undoClear() throws(Refusal) {
        switch self {
        case .off: self = .stopped
        case .stopped: throw .keptAlready
        case .engaged: throw .alreadyOn
        }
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
