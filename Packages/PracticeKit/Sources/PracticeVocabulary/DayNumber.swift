import Foundation

/// A calendar day, as the journal keeps one: how many days it comes after
/// 2001-01-01, of the day as lived in the time zone of the calendar it was
/// read in. The day after day N is day N + 1, so days subtract.
///
/// A date's day is its Gregorian year, month and day in the calendar's
/// time zone, whatever calendar the person's Mac is set to. Under the
/// Japanese calendar the year starts again at an era's change, under the
/// Chinese a month repeats in a leap year, and the Buddhist counts 543
/// years ahead; every calendar starts a day at local midnight, so the
/// days themselves are the same. The days between are counted from that
/// year, month and day at midnight in a fixed GMT calendar, never in the
/// local one, where a day daylight saving shortens or lengthens isn't 24
/// hours long.
///
/// The days kept run from 1900-01-01 through 2199-12-31: a moment outside
/// them is on the nearest of them.
public struct DayNumber: RawRepresentable, Hashable, Comparable, Sendable {
    /// The days after 2001-01-01: 0 for that day, -1 for the day before.
    public let rawValue: Int

    /// The day `rawValue` counts to; nil outside the days kept.
    public init?(rawValue: Int) {
        guard Self.kept.contains(rawValue) else { return nil }
        self.rawValue = rawValue
    }

    /// The day the journal kept as `rawValue`, which it only ever keeps
    /// from a day.
    package init(kept rawValue: Int) {
        self.rawValue = rawValue
    }

    /// The day `date` falls on in `calendar`'s time zone, or the nearest
    /// day kept.
    public init(_ date: Date, in calendar: Calendar) {
        let day = Self.gregorian(in: calendar.timeZone).dateComponents(
            [.year, .month, .day], from: date)
        let count = Self.daysAfter2001(Self.gmt.date(from: day) ?? date)
        rawValue = min(max(count, Self.kept.lowerBound), Self.kept.upperBound)
    }

    /// Where the day begins in `calendar`'s time zone.
    public func start(in calendar: Calendar) -> Date {
        let day = Self.gmt.dateComponents(
            [.year, .month, .day], from: Self.midnightGMT(of: rawValue))
        return Self.gregorian(in: calendar.timeZone).date(from: day) ?? .distantPast
    }

    /// The raw values of the days that begin within `interval` in
    /// `calendar`'s time zone, for a read of a range of kept days: of the
    /// days kept alone, however far the interval reaches.
    package static func rawValues(
        beginningIn interval: DateInterval, in calendar: Calendar
    ) -> Range<Int> {
        let first = firstBeginning(atOrAfter: interval.start, in: calendar)
        let end = firstBeginning(atOrAfter: interval.end, in: calendar)
        return first..<end
    }

    /// The raw values of `days`, for a read of them.
    package static func rawValues(of days: ClosedRange<DayNumber>) -> Range<Int> {
        days.lowerBound.rawValue..<days.upperBound.rawValue + 1
    }

    /// The raw values of the days of the calendar year of the day
    /// `rawValue`.
    package static func rawValues(ofYearOf rawValue: Int) -> Range<Int> {
        let year = gmt.component(.year, from: midnightGMT(of: rawValue))
        guard let first = gmt.date(from: DateComponents(year: year, month: 1, day: 1)),
            let next = gmt.date(from: DateComponents(year: year + 1, month: 1, day: 1))
        else { return rawValue..<rawValue + 1 }
        return daysAfter2001(first)..<daysAfter2001(next)
    }

    /// The raw value of the first day kept that begins at or after `date`
    /// in `calendar`'s time zone, or of the day after the last.
    private static func firstBeginning(atOrAfter date: Date, in calendar: Calendar) -> Int {
        let day = DayNumber(date, in: calendar)
        return day.start(in: calendar) < date ? day.rawValue + 1 : day.rawValue
    }

    /// Whether `left` comes before `right`.
    public static func < (left: DayNumber, right: DayNumber) -> Bool {
        left.rawValue < right.rawValue
    }

    /// 1900-01-01 through 2199-12-31.
    private static let kept = -36_890...72_682
    /// The length of every day in GMT, which keeps no daylight saving.
    private static let secondsInAGMTDay = 86_400.0
    private static let gmt = gregorian(in: .gmt)

    /// The days from 2001-01-01 to `midnight`, a midnight in GMT.
    private static func daysAfter2001(_ midnight: Date) -> Int {
        Int((midnight.timeIntervalSinceReferenceDate / secondsInAGMTDay).rounded(.down))
    }

    /// The midnight in GMT that begins the day `rawValue`.
    private static func midnightGMT(of rawValue: Int) -> Date {
        Date(timeIntervalSinceReferenceDate: Double(rawValue) * secondsInAGMTDay)
    }

    private static func gregorian(in timeZone: TimeZone) -> Calendar {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = timeZone
        return gregorian
    }
}
