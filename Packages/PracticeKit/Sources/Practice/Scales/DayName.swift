import Foundation

extension Date {
    /// The day it falls on, as a scale's pass is dated: "today", or
    /// "Nov 20", with the year when it isn't this one: "Nov 5, 2025".
    public func dayName(today: Date = .now, calendar: Calendar = .current) -> String {
        guard !calendar.isDate(self, inSameDayAs: today) else { return "today" }
        var style = Date.FormatStyle.dateTime.month(.abbreviated).day()
        if !calendar.isDate(self, equalTo: today, toGranularity: .year) { style = style.year() }
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        if let locale = calendar.locale { style.locale = locale }
        return formatted(style)
    }
}
