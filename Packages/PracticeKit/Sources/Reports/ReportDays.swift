import Foundation

/// The days a report covers, as Share Practice Report offers them: as
/// many dates as each names, from the start of the first, today among
/// them. Each ends now, or as its last day ends.
public enum ReportDays: Equatable, Sendable {
    /// This week, from its first day.
    case thisWeek
    /// Since the last lesson, from its day; with none, the last 7 days.
    case sinceLesson(Date?)
    /// The last 30 days.
    case last30Days
    /// From the earlier of the two days chosen to the end of the later,
    /// never past now, whichever was typed first.
    case chosen(first: Date, last: Date)

    /// The days as of `now`, named by `calendar`.
    public func interval(at now: Date, calendar: Calendar = .current) -> DateInterval {
        let today = calendar.startOfDay(for: now)
        switch self {
        case .thisWeek:
            return DateInterval(
                start: calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? today, end: now)
        case .sinceLesson(let lesson?):
            return DateInterval(start: min(calendar.startOfDay(for: lesson), today), end: now)
        case .sinceLesson(nil):
            return Self.days(7, endingOn: today, at: now, calendar: calendar)
        case .last30Days:
            return Self.days(30, endingOn: today, at: now, calendar: calendar)
        case .chosen(let first, let last):
            let start = calendar.startOfDay(for: min(first, last))
            let after = calendar.date(
                byAdding: .day, value: 1, to: calendar.startOfDay(for: max(first, last)))
            return DateInterval(start: start, end: max(start, min(after ?? now, now)))
        }
    }

    /// `count` dates up to `now`, the last `today`: "30 days" counted back
    /// from now named one day too many.
    private static func days(
        _ count: Int, endingOn today: Date, at now: Date, calendar: Calendar
    ) -> DateInterval {
        DateInterval(
            start: calendar.date(byAdding: .day, value: 1 - count, to: today) ?? today, end: now)
    }
}
