import Foundation

/// The practice method's counts that every module reads alike, kept
/// here once (docs/design.md, *The method*): the coach, the journal's
/// reads and their copy can't disagree on what passed, what is full
/// speed or how far back is recent, as they could with a copy each.
public enum PracticeMethod {
    /// Clean runs in a row that pass an item, and hold a tempo: one clean
    /// run could be luck.
    public static let cleanInARow = 5

    /// Full speed as a share of a song's full speed: a run at this speed
    /// or faster is at full speed, and one slower never is.
    public static let fullSpeed = 1.0

    /// How many whole days back, today's among them, a song's practice
    /// says where the person is with it: whether it is moving, the tempo
    /// it was left off at and a section ahead of it. A tempo held longer
    /// ago than that isn't where they left off. Every reader takes the
    /// days from ``recentWindow(endingAt:calendar:)``.
    public static let recentDays = 90

    /// The recent days as of `now`: the ``recentDays`` whole days by
    /// `calendar` ending with `now`'s own, from midnight of the day
    /// `recentDays - 1` days before it, up to `now`. On December 9 the
    /// 90 days begin at midnight on September 11: all of that day counts,
    /// whatever the time now, and nothing of September 10. Nil only where
    /// `calendar` can't count back that far.
    public static func recentWindow(endingAt now: Date, calendar: Calendar) -> DateInterval? {
        let today = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: 1 - recentDays, to: today)
        else { return nil }
        return DateInterval(start: start, end: now)
    }
}

extension PracticeMethod {
    /// Whether `cleanInOrder`, runs clean or not in the order played,
    /// hold `inARow` clean in a row: the method's pass. Never with an
    /// `inARow` under 1.
    public static func holds(_ cleanInOrder: some Sequence<Bool>, inARow: Int = cleanInARow) -> Bool
    {
        guard inARow > 0 else { return false }
        var run = 0
        for isClean in cleanInOrder {
            run = isClean ? run + 1 : 0
            if run >= inARow { return true }
        }
        return false
    }
}
