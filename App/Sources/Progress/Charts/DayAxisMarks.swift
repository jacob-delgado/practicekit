import Charts
import Practice
import SwiftUI

extension View {
    /// Days along a chart's x axis (docs/design.md, *Progress*): `axis`'s
    /// whole days, a mark every day, week or month, each labeled with its
    /// date and a day's label under its day. Left to itself, a chart of one
    /// day spread it over clock hours.
    func dayAxis(_ axis: DayAxis) -> some View {
        chartXScale(domain: axis.domain)
            .chartXAxis {
                AxisMarks(values: .stride(by: axis.step)) { _ in
                    AxisGridLine()
                    AxisTick()
                    AxisValueLabel(
                        format: .dateTime.month(.abbreviated).day(),
                        centered: axis.step == .day)
                }
            }
    }
}

#Preview("One day, a week's axis") {
    let today = Calendar.current.startOfDay(for: .now)
    return Chart {
        BarMark(x: .value("Day", today, unit: .day), y: .value("Minutes", 20))
    }
    .dayAxis(DayAxis(lastDays: 7, dataDays: [today], today: .now))
    .frame(width: 812, height: 160)
    .padding()
}

#Preview("Thirty days, by week") {
    let today = Calendar.current.startOfDay(for: .now)
    let minutes = (0..<30).compactMap { offset in
        Calendar.current.date(byAdding: .day, value: -offset, to: today).map {
            (day: $0, minutes: 10 + offset % 4 * 5)
        }
    }
    return Chart(minutes, id: \.day) { day in
        BarMark(x: .value("Day", day.day, unit: .day), y: .value("Minutes", day.minutes))
    }
    .dayAxis(DayAxis(lastDays: 30, dataDays: minutes.map(\.day), today: .now))
    .frame(width: 812, height: 160)
    .padding()
}
