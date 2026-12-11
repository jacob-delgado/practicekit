/// Which of several sounds plays, one at a time, as a report's takes or an
/// imported song's instruments are heard: none, or the one last started,
/// until it is stopped or plays to its end.
public enum SoundPlayback<Sound: Equatable & Sendable>: Equatable, Sendable {
    /// Nothing plays.
    case stopped
    /// `Sound` plays.
    case playing(Sound)

    /// The sound playing; nil when none is.
    public var sound: Sound? {
        if case .playing(let sound) = self { sound } else { nil }
    }

    /// `sound` played to its end: nothing plays now, unless another sound
    /// has started since, which plays on.
    public func ended(_ sound: Sound) -> SoundPlayback {
        self == .playing(sound) ? .stopped : self
    }
}
