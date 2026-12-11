import Foundation

/// A Progress chart's day axis (docs/design.md, *Progress*): the range
/// chosen, in whole days ending with today, so one day of data is one
/// narrow bar or dot labeled with its date. Left to itself, a chart of
/// one day spread it over the clock, a bar from 4 AM to 8 PM under
/// "12 AM…6 PM".
public struct DayAxis: Equatable, Sendable {
    /// From the start of the first day to the end of today.
    public let domain: ClosedRange<Date>
    /// The step between labeled marks: a day, a week or a month, so the
    /// labels fit whatever the span.
    public let step: Calendar.Component

    /// The fewest days an axis spans: a single day filled the chart.
    public static let fewestDays = 7

    /// The axis of the last `lastDays` days, today among them, or with
    /// none, of every day from the first of `dataDays`, a week at the
    /// least.
    public init(lastDays: Int?, dataDays: [Date], today: Date, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: today)
        let shortest = Self.days(-(Self.fewestDays - 1), from: today, calendar)
        let first =
            lastDays.map { Self.days(-($0 - 1), from: today, calendar) }
            ?? min(dataDays.map(calendar.startOfDay).min() ?? shortest, shortest)
        domain = first...Self.days(1, from: today, calendar)
        let span = calendar.dateComponents([.day], from: first, to: today).day ?? 0
        step =
            switch span {
            case ..<14: .day
            case ..<98: .weekOfYear
            default: .month
            }
    }

    /// The start of the day `count` days from `day`.
    private static func days(_ count: Int, from day: Date, _ calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: count, to: day) ?? day
    }
}
