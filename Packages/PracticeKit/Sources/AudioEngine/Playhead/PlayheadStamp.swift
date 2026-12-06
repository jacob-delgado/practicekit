/// A ``Playhead`` as of a moment: what the listener heard then, to carry on
/// from at the playhead's rate until the next one arrives.
public struct PlayheadStamp: Equatable, Sendable {
    /// The longest a stamp is carried on from: about ten blocks, so a
    /// stalled audio thread doesn't send the playhead running away.
    public static let longestReach = 0.25

    /// What was heard.
    public let playhead: Playhead
    /// When, in host seconds; nil when rendering offline, where it is heard
    /// as soon as it is rendered.
    public let hostSeconds: Double?
    /// The song's samples per second.
    public let sampleRate: Double

    /// `playhead`, heard at `hostSeconds`, in a song at `sampleRate`.
    public init(playhead: Playhead, hostSeconds: Double?, sampleRate: Double) {
        self.playhead = playhead
        self.hostSeconds = hostSeconds
        self.sampleRate = sampleRate
    }

    /// The song frame heard at `host` seconds: moved on from the stamp at
    /// its rate, never back before it and for at most ``longestReach``.
    public func frame(atHost host: Double) -> Double {
        guard let hostSeconds else { return playhead.frame }
        let elapsed = min(max(host - hostSeconds, 0), Self.longestReach)
        return playhead.frame + elapsed * sampleRate * playhead.rate
    }
}
