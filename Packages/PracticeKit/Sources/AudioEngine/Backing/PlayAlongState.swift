/// Whether what plays along on Play, a drone or a drum groove, is playing,
/// or its last start couldn't reach the sound output. One value, so a
/// failure never shows while it plays.
public enum PlayAlongState: Equatable, Sendable {
    /// Not playing.
    case stopped
    /// Looping through the sound output.
    case playing
    /// Not playing: the last start couldn't reach the sound output.
    case couldNotStart

    /// Whether it is playing.
    public var isPlaying: Bool { self == .playing }

    /// The backing started, or started again as its sound changed.
    public mutating func started() {
        self = .playing
    }

    /// A start, or a start again as its sound changed, failed.
    public mutating func startFailed() {
        self = .couldNotStart
    }

    /// It stops, as asked, as another choice is made or as Play is left;
    /// a start that failed is no longer said, as it was another choice's,
    /// or the person moved on from it.
    public mutating func stop() {
        self = .stopped
    }
}
