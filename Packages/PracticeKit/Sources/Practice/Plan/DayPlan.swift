/// How the day is planned before a session (docs/design.md, *Today*): the
/// length chosen, and the sitting the plan is for. Past
/// ``SessionPlan/longest`` minutes the day is two sittings, unless the
/// person plans it as one; once the first starts, the second waits for
/// the person's return, kept apart from it (``Kept``), so a quit during
/// the break loses nothing.
///
/// Driven by events, each answered in every state and left as it is where
/// it doesn't concern the plan: a transition never refuses, and returns
/// what to do with the kept second sitting, for its owner to carry out.
public struct DayPlan: Equatable, Sendable {
    /// What happens to the second sitting kept for the person's return.
    public enum Kept: Equatable, Sendable {
        /// Keep the second sitting of a day of these minutes.
        case keep(dayMinutes: Int)
        /// Forget it: started, or the day planned afresh.
        case forget
    }

    /// How long the person plans to practice; nothing is preselected.
    public private(set) var length: PlannedLength
    /// Which sitting of the day the plan is for.
    public private(set) var sitting: Sitting

    /// No length chosen yet, for the day's first sitting. Every other
    /// plan is reached through the events, which keep the length and the
    /// sitting together: a second sitting goes only with its own day's
    /// length.
    public init() {
        length = .unchosen
        sitting = .first
    }

    /// How the day is planned past an hour and a half: as two sittings,
    /// the default, or as one; nil for a day that fits in one, and for
    /// its second sitting.
    public var daySittings: DaySittings? {
        guard let minutes = length.minutes, SessionPlan.sittings(of: minutes).count > 1 else {
            return nil
        }
        return switch sitting {
        case .first: .two
        case .whole: .one
        case .second: nil
        }
    }

    /// `length` chosen. Another length than its second sitting's is
    /// another plan for the day, so the second is forgotten; none chosen,
    /// as after a session, keeps it for the return. A day planned as one
    /// sitting is split again at another length.
    public mutating func choose(_ length: PlannedLength) -> Kept? {
        let before = self.length
        self.length = length
        if case .second(let day) = sitting, let chosen = length.minutes, chosen != day {
            sitting = .first
            return .forget
        }
        if sitting == .whole, length.minutes != before.minutes { sitting = .first }
        return nil
    }

    /// The day past an hour and a half planned as `sittings`; nothing
    /// for a day that fits in one, or its second sitting.
    public mutating func plan(as sittings: DaySittings) {
        guard daySittings != nil else { return }
        sitting = sittings == .one ? .whole : .first
    }

    /// A session started from the plan. After the first of two sittings
    /// the second is kept for the person's return; after the second, or
    /// a long day in one, the day's plan is done and a length is chosen
    /// afresh. Nothing with no length chosen.
    public mutating func sessionStarted() -> Kept? {
        guard let minutes = length.minutes else { return nil }
        guard let next = sitting.afterStarting(dayOf: minutes) else {
            self = DayPlan()
            return .forget
        }
        sitting = next
        guard case .second(let day) = next else { return nil }
        return .keep(dayMinutes: day)
    }

    /// The session just ended was a false start: after a long day's first
    /// sitting, no second waits, and the day is planned afresh.
    public mutating func falseStart() -> Kept? {
        guard case .second = sitting else { return nil }
        sitting = .first
        return .forget
    }

    /// The second sitting kept for the person, of a day of `dayMinutes`,
    /// taken up with its length; with none kept, a second sitting planned
    /// is the first again.
    public mutating func restore(secondOfDay dayMinutes: Int?) {
        guard let dayMinutes else {
            if case .second = sitting { sitting = .first }
            return
        }
        sitting = .second(ofDay: dayMinutes)
        if length.minutes != dayMinutes { length = .other(dayMinutes) }
    }
}

/// How a long day is planned, chosen under its plan.
public enum DaySittings: Hashable, CaseIterable, Sendable {
    /// Two sittings with a long break between, the default.
    case two
    /// All of it in one sitting.
    case one

    /// Its segment: "Two Sittings".
    public var label: String {
        switch self {
        case .two: "Two Sittings"
        case .one: "One Sitting"
        }
    }

    /// The other way, for the menu's command.
    public var other: Self { self == .two ? .one : .two }
}
