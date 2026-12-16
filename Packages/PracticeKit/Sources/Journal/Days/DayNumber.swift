import Foundation

/// A calendar day, as the journal keeps one: its Gregorian year, month and
/// day as the digits `yyyymmdd`, in the time zone of the calendar it was
/// read in.
///
/// The digits are Gregorian whatever calendar the person's Mac is set to.
/// Under the Japanese calendar the year starts again at an era's change,
/// under the Chinese a month repeats in a leap year, and the Buddhist
/// counts 543 years ahead, so their digits would break the days' order;
/// every calendar starts a day at local midnight, so the days themselves
/// are the same.
public struct DayNumber: RawRepresentable, Hashable, Comparable, Sendable {
    /// The digits `yyyymmdd`.
    public let rawValue: Int

    /// The day of `rawValue`'s digits; nil when they name no Gregorian day.
    public init?(rawValue: Int) {
        let parts = DateComponents(
            year: rawValue / 10_000, month: rawValue / 100 % 100, day: rawValue % 100)
        guard rawValue > 0, parts.isValidDate(in: Self.gregorian(in: .gmt)) else { return nil }
        self.rawValue = rawValue
    }

    /// The day the journal kept as `rawValue`, which it only ever keeps
    /// from a day.
    init(kept rawValue: Int) {
        self.rawValue = rawValue
    }

    /// The day `date` falls on in `calendar`'s time zone.
    public init(_ date: Date, in calendar: Calendar) {
        let parts = Self.gregorian(in: calendar.timeZone).dateComponents(
            [.year, .month, .day], from: date)
        rawValue = (parts.year ?? 0) * 10_000 + (parts.month ?? 0) * 100 + (parts.day ?? 0)
    }

    /// Where the day begins in `calendar`'s time zone.
    public func start(in calendar: Calendar) -> Date {
        let parts = DateComponents(
            year: rawValue / 10_000, month: rawValue / 100 % 100, day: rawValue % 100)
        return Self.gregorian(in: calendar.timeZone).date(from: parts) ?? .distantPast
    }

    /// The raw values of the days that begin within `interval` in
    /// `calendar`'s time zone, for a read of a range of kept days.
    static func rawValues(beginningIn interval: DateInterval, in calendar: Calendar) -> Range<Int> {
        firstBeginning(atOrAfter: interval.start, in: calendar)
            .rawValue..<firstBeginning(atOrAfter: interval.end, in: calendar).rawValue
    }

    /// The first day that begins at or after `date` in `calendar`'s time
    /// zone.
    /// The raw values of the days of the calendar year of the day
    /// `rawValue`.
    static func rawValues(ofYearOf rawValue: Int) -> Range<Int> {
        let year = rawValue / 10_000
        return year * 10_000..<(year + 1) * 10_000
    }

    private static func firstBeginning(atOrAfter date: Date, in calendar: Calendar) -> DayNumber {
        let day = DayNumber(date, in: calendar)
        let start = day.start(in: calendar)
        guard start < date else { return day }
        let gregorian = gregorian(in: calendar.timeZone)
        return DayNumber(gregorian.date(byAdding: .day, value: 1, to: start) ?? date, in: calendar)
    }

    /// Whether `left` comes before `right`.
    public static func < (left: DayNumber, right: DayNumber) -> Bool {
        left.rawValue < right.rawValue
    }

    private static func gregorian(in timeZone: TimeZone) -> Calendar {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = timeZone
        return gregorian
    }
}
