/// How long the person plans to practice today. Nothing is preselected
/// (docs/design.md, *Today*): unchosen, one of the offered lengths, or Other
/// with minutes of their own.
public enum PlannedLength: Equatable, Sendable {
    /// Not chosen yet; Start Session waits for a choice.
    case unchosen
    /// One of ``presets``.
    case preset(Int)
    /// Other, with these minutes.
    case other(Int)

    /// The lengths offered, in minutes.
    public static let presets = [5, 10, 15, 20, 30, 45, 60]
    /// The minutes Other allows.
    public static let otherRange = 1...180
    /// Other's minutes when it is first chosen with nothing to start from.
    public static let otherStart = 25

    /// The minutes planned, or nil when unchosen.
    public var minutes: Int? {
        switch self {
        case .unchosen: nil
        case .preset(let minutes), .other(let minutes): minutes
        }
    }

    /// Whether Other is chosen.
    public var isOther: Bool {
        if case .other = self { true } else { false }
    }

    /// Chooses Other, starting from the minutes already chosen if any.
    public mutating func chooseOther() {
        self = .other(Self.clamped(minutes ?? Self.otherStart))
    }

    /// Sets Other's minutes, kept within ``otherRange``.
    public mutating func setOther(_ minutes: Int) {
        self = .other(Self.clamped(minutes))
    }

    private static func clamped(_ minutes: Int) -> Int {
        min(max(minutes, otherRange.lowerBound), otherRange.upperBound)
    }
}
