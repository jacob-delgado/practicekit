/// What the scale step plays to hear the scale: nothing; the scale after
/// its home's major or minor; its backing chords, with or without a drone;
/// or the drone alone. One at a time, each button changing it.
public enum StepSound: Hashable, Sendable {
    /// Nothing.
    case silent
    /// The scale after its home's major or minor, with its own click.
    case comparison
    /// The backing chords with their own click, and a drone if asked.
    case chords(drone: Bool)
    /// A drone on home, under the bar's click if it runs.
    case drone
    /// An ear check's round: the scale, or its home's major or minor when
    /// `yardstick`, alone over a drone with its own click.
    case alone(yardstick: Bool)

    /// What happens to the bar's click as the sound changes.
    public enum Handover: Hashable, Sendable {
        /// Stop it: the new sound clicks.
        case takeClick
        /// Start it again if it ran before: the sound that clicked stopped.
        case giveClickBack
    }

    /// Whether the chords are playing.
    public var hasChords: Bool { if case .chords = self { true } else { false } }

    /// Whether the drone is playing.
    public var hasDrone: Bool { self == .drone || self == .chords(drone: true) }

    /// Whether a drone sounds, its own or under the comparison or an ear
    /// check's round: what the drone's toggle shows.
    public var soundsDrone: Bool {
        switch self {
        case .drone, .comparison, .alone, .chords(drone: true): true
        case .silent, .chords(drone: false): false
        }
    }

    /// Whether it clicks the beat itself.
    public var clicks: Bool {
        switch self {
        case .comparison, .chords, .alone: true
        case .silent, .drone: false
        }
    }

    /// After pressing the comparison: it starts, or stops if it was playing.
    public func togglingComparison() -> StepSound { self == .comparison ? .silent : .comparison }

    /// After pressing the chords: on or off, the drone kept as it was.
    public func togglingChords() -> StepSound {
        switch self {
        case .chords(let drone): drone ? .drone : .silent
        case .drone: .chords(drone: true)
        case .silent, .comparison, .alone: .chords(drone: false)
        }
    }

    /// After pressing the drone: on or off, the chords kept as they were.
    /// The comparison and an ear check's round play over a drone, so
    /// pressing it then turns it off, and them with it.
    public func togglingDrone() -> StepSound {
        switch self {
        case .chords(let drone): .chords(drone: !drone)
        case .drone, .comparison, .alone: .silent
        case .silent: .drone
        }
    }

    /// After Space, which plays and stops: whatever sounds stops; with
    /// nothing sounding, the backing chords start, or the drone alone for
    /// a scale without `backingChords`.
    public func togglingPlay(backingChords: Bool) -> StepSound {
        guard self == .silent else { return .silent }
        return backingChords ? .chords(drone: false) : .drone
    }

    /// What keeps playing when the bar's click starts: the drone, never a
    /// second click.
    public var underTheBarsClick: StepSound { clicks ? (hasDrone ? .drone : .silent) : self }

    /// What the bar's click does going from this sound to `next`, if anything.
    public func handover(to next: StepSound) -> Handover? {
        switch (clicks, next.clicks) {
        case (false, true): .takeClick
        case (true, false): .giveClickBack
        default: nil
        }
    }
}
