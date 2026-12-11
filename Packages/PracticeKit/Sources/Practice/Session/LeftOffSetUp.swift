/// Whether the step's song is still to be set to the tempo its first run
/// asks for, where the song was left off: a cold run's, or a
/// play-through's of another song. It is set once a step, as a player
/// first shows the song with its tempo known, so a tempo the person
/// chooses after it stays, there and on coming back to the song from
/// another screen.
public enum LeftOffSetUp: Equatable, Sendable {
    /// Still to set, as the step begins.
    case due
    /// Set this step: the tempo is the person's to change now.
    case done

    /// Takes `bpm`, the tempo the step asks for (or none), to set the song
    /// to as a player shows it with its tempo known: the tempo the first
    /// time one is asked for; nil after that, and while none is.
    public mutating func take(_ bpm: Int?) -> Int? {
        guard self == .due, let bpm else { return nil }
        self = .done
        return bpm
    }
}
