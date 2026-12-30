import Foundation

/// The days a report covers, as Share Practice Report offers them: as
/// many dates as each names, from the start of the first, today among
/// them. Each ends now, or as its last day ends.
public enum ReportDays: Equatable, Sendable {
    /// The last 7 days, counted back as the last 30 are: never from the
    /// first day of a week, which each Mac sets as it's told, so the days
    /// are the same to whoever reads them.
    case last7Days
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
        case .last7Days, .sinceLesson(nil):
            return Self.days(7, endingOn: today, at: now, calendar: calendar)
        case .sinceLesson(let lesson?):
            return DateInterval(start: min(calendar.startOfDay(for: lesson), today), end: now)
        case .last30Days:
            return Self.days(30, endingOn: today, at: now, calendar: calendar)
        case .chosen(let first, let last):
            let start = calendar.startOfDay(for: min(first, last))
            let after = calendar.date(
                byAdding: .day, value: 1, to: calendar.startOfDay(for: max(first, last)))
            return DateInterval(start: start, end: max(start, min(after ?? now, now)))
        }
    }

    /// The days as of `now`, said as the line under the choices says
    /// them, in `calendar`'s dates written for `locale`, the count in
    /// parentheses, apart from a year's comma: "Dec 5 to today (7
    /// days)"; "Dec 8, your last lesson, to today (4 days)"; "Dec 7 (1
    /// day)"; a date in another year than now's with its year. With no
    /// lesson marked, how to mark one.
    public func span(
        at now: Date, calendar: Calendar = .current, locale: Locale = .current
    ) -> String {
        let interval = interval(at: now, calendar: calendar)
        let first = calendar.startOfDay(for: interval.start)
        let last = calendar.startOfDay(for: max(interval.start, interval.end - 1))
        let count = (calendar.dateComponents([.day], from: first, to: last).day ?? 0) + 1
        let name = { Self.name(of: $0, at: now, calendar: calendar, locale: locale) }
        // The lesson's day named apart, set off by commas from the rest.
        let lesson = if case .sinceLesson(.some) = self { ", your last lesson" } else { "" }
        let dates =
            first == last
            ? name(first) + lesson
            : name(first) + (lesson.isEmpty ? "" : lesson + ",") + " to \(name(last))"
        let said = "\(dates) (\(count == 1 ? "1 day" : "\(count) days"))"
        guard case .sinceLesson(nil) = self else {
            return said.prefix(1).uppercased() + said.dropFirst()
        }
        return "No lesson marked yet, so \(said). To mark one, choose its day in the Journal, "
            + "then Mark as Lesson Day."
    }

    /// `day` as the span says it: "today", or "Dec 5", with its year
    /// when it isn't now's.
    private static func name(
        of day: Date, at now: Date, calendar: Calendar, locale: Locale
    ) -> String {
        guard day != calendar.startOfDay(for: now) else { return "today" }
        let style = Date.FormatStyle(
            locale: locale, calendar: calendar, timeZone: calendar.timeZone
        )
        .month(.abbreviated).day()
        let sameYear = calendar.component(.year, from: day) == calendar.component(.year, from: now)
        return day.formatted(sameYear ? style : style.year())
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
