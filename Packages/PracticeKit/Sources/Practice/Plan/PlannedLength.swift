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
    public static let otherRange = 5...180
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

/// Which sitting of the day a plan is for (docs/design.md, *Today*). Past
/// ``SessionPlan/longest`` minutes a day is two sittings with a long break
/// between, unless the person plans it as one; the second is planned when
/// the person comes back.
public enum Sitting: Equatable, Sendable {
    /// The day's only sitting, or the first of two.
    case first
    /// The second of two, the first started, of a day of these minutes.
    case second(ofDay: Int)
    /// A day past the split planned in one sitting, as the person chose.
    case whole

    /// The minutes to plan for this sitting of a day of `dayMinutes`: all
    /// of them in one sitting, else the first's longer half, or the
    /// second's own day's other half.
    public func plannedMinutes(ofDay dayMinutes: Int) -> Int {
        switch self {
        case .first: SessionPlan.sittings(of: dayMinutes)[0]
        case .second(let day): SessionPlan.sittings(of: day).last ?? day
        case .whole: dayMinutes
        }
    }

    /// The sitting to plan once this one starts, on a day of `dayMinutes`:
    /// the same again for a day in one sitting, the second after the
    /// first of two, and nil after the second or a long day planned whole,
    /// the day's plan done.
    public func afterStarting(dayOf dayMinutes: Int) -> Sitting? {
        switch self {
        case .first where SessionPlan.sittings(of: dayMinutes).count > 1:
            .second(ofDay: dayMinutes)
        case .first: .first
        case .second, .whole: nil
        }
    }
}
