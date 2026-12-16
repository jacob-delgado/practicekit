/// Where a stem sits between the speakers.
public enum Placement: String, Sendable, CaseIterable, Codable {
    /// Both speakers, as recorded.
    case center
    /// Folded to mono in the left speaker only.
    case left
    /// Folded to mono in the right speaker only.
    case right
}

/// One stem's fader strip.
public struct StemSettings: Equatable, Sendable, Codable {
    /// Linear gain, 0 (silent) to 1 (as separated); above 1 boosts.
    public var volume: Float = 1
    /// Left out of the mix unless another stem is soloed and this one is too.
    public var isMuted = false
    /// When any stem is soloed, only soloed stems play.
    public var isSoloed = false
    /// Where the stem sits between the speakers.
    public var placement = Placement.center

    /// Default settings: full volume, centered, neither muted nor soloed.
    public init() {}
}
