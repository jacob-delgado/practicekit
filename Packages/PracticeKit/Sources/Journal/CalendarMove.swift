import Foundation

/// A move of the day the keyboard is on in the journal's calendar, as
/// Calendar's month view moves it: a day with ← and →, a week with ↑ and
/// ↓, a month with Page Up and Page Down.
public enum CalendarMove: Equatable, Sendable, CaseIterable {
    case previousDay, nextDay, previousWeek, nextWeek, previousMonth, nextMonth

    /// The start of the day this move lands on from `day`, in `calendar`:
    /// by the calendar's days, so a day the clocks change on is one day
    /// still, and a month on from the 31st lands on a shorter month's
    /// last day.
    public func day(from day: Date, in calendar: Calendar) -> Date {
        let (component, count): (Calendar.Component, Int) =
            switch self {
            case .previousDay: (.day, -1)
            case .nextDay: (.day, 1)
            case .previousWeek: (.day, -7)
            case .nextWeek: (.day, 7)
            case .previousMonth: (.month, -1)
            case .nextMonth: (.month, 1)
            }
        let start = calendar.startOfDay(for: day)
        return calendar.date(byAdding: component, value: count, to: start).map {
            calendar.startOfDay(for: $0)
        } ?? start
    }
}
