import Foundation

/// Flash cards in three Leitner boxes (docs/design.md, *The method*): box 1
/// is reviewed every day, box 2 every 3 days, box 3 every week. Right moves
/// a card up a box; wrong sends it back to box 1.
public enum Leitner {
    /// Days between reviews for boxes 1, 2 and 3.
    public static let days = [1, 3, 7]

    /// How often a card in `box` comes up: "Every day", "Every 3 days",
    /// "Every week". Plainer than a box number.
    public static func howOften(box: Int) -> String {
        switch days[min(max(box, 1), days.count) - 1] {
        case 1: "Every day"
        case 7: "Every week"
        case let days: "Every \(days) days"
        }
    }

    /// The box after a review of a card in `box`.
    public static func box(after box: Int, wasRight: Bool) -> Int {
        wasRight ? min(box + 1, days.count) : 1
    }

    /// Whether a card in `box`, last reviewed at `reviewed` (nil if never),
    /// is due on `now`'s day.
    public static func isDue(
        box: Int, reviewed: Date?, now: Date, calendar: Calendar = .current
    ) -> Bool {
        guard let reviewed else { return true }
        let wait = days[min(max(box, 1), days.count) - 1]
        let elapsed =
            calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: reviewed), to: calendar.startOfDay(for: now)
            ).day ?? 0
        return elapsed >= wait
    }
}
