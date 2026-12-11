/// Whether what plays along on Play, a drone or a drum groove, is playing,
/// or its last start couldn't reach the sound output. One value, so a
/// failure never shows while it plays. Any state leads to any other, as a
/// start succeeds or fails or it stops, so it is set, with no transitions
/// of its own.
public enum PlayAlongState: Equatable, Sendable {
    /// Not playing.
    case stopped
    /// Looping through the sound output.
    case playing
    /// Not playing: the last start couldn't reach the sound output.
    case couldNotStart
}
