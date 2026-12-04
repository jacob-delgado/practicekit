import Foundation
import Journal

/// Chord changes per minute, for Progress's chart.
extension ProgressModel {
    /// A change's best minute in a day.
    struct ChangeDay: Identifiable {
        /// The change, as said: "G to D".
        let change: String
        let day: Date
        let count: Int
        var id: String { "\(change)-\(day.timeIntervalSince1970)" }
    }

    /// Each change's best minute a day, for the four changes drilled most.
    static func changeDays(_ minutes: [ChangeMinute], calendar: Calendar) -> [ChangeDay] {
        let counts = Dictionary(grouping: minutes, by: \.change).mapValues(\.count)
        let top = Set(
            counts.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(4).map(\.key))
        let best = minutes.filter { top.contains($0.change) }.reduce(into: [String: ChangeMinute]())
        { best, minute in
            let key =
                "\(minute.change)|\(calendar.startOfDay(for: minute.at).timeIntervalSince1970)"
            if (best[key]?.count ?? -1) < minute.count { best[key] = minute }
        }
        return best.values.map {
            ChangeDay(
                change: $0.change.replacingOccurrences(of: "→", with: " to "),
                day: calendar.startOfDay(for: $0.at), count: $0.count)
        }
        .sorted { ($0.day, $0.change) < ($1.day, $1.change) }
    }
}
