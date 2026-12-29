import Foundation
import Theory

/// Flash cards in three Leitner boxes (docs/design.md, *The method*): box 1
/// is reviewed every day, box 2 every 3 days, box 3 every week. Right moves
/// a card due up a box; wrong sends it back to box 1.
public enum Leitner {
    /// Days between reviews for boxes 1, 2 and 3.
    public static let days = [1, 3, 7]

    /// Whether a card in `box` is learned: in the last box, the weekly
    /// one. The one meaning of "learned" wherever the app counts cards,
    /// as a card answered right once has only left the daily box.
    public static func isLearned(box: Int) -> Bool { box == days.count }

    /// How often a card in `box` comes up: "Every day", "Every 3 days",
    /// "Every week". Plainer than a box number.
    public static func howOften(box: Int) -> String {
        switch days[min(max(box, 1), days.count) - 1] {
        case 1: "Every day"
        case 7: "Every week"
        case let days: "Every \(days) days"
        }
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

extension Leitner {
    /// The start of the earliest day whose review can keep a card from
    /// being due on `now`'s day: one reviewed before it is due in every
    /// box, so no earlier answer need be read.
    public static func lookBack(from now: Date, calendar: Calendar = .current) -> Date {
        let longest = days.max() ?? 1
        let today = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .day, value: 1 - longest, to: today) ?? today
    }

    /// Where a card stands: its box, and when it was last reviewed.
    public struct Standing: Equatable, Sendable {
        /// Its box, 1 to 3.
        public let box: Int
        /// When it was last reviewed; nil if never, or before the
        /// ``Leitner/lookBack(from:calendar:)``, which leaves it due.
        public let reviewed: Date?

        /// A card in `box`, last reviewed at `reviewed`.
        public init(box: Int, reviewed: Date?) {
            self.box = box
            self.reviewed = reviewed
        }
    }

    /// The box after a review on `now`'s day of a card standing at
    /// `standing` (nil if new). Right moves a card due up a box; right
    /// before it is due keeps its box, so answering a deck over again in
    /// one sitting doesn't carry its cards to the weekly box; wrong sends
    /// it back to box 1.
    public static func box(
        after standing: Standing?, wasRight: Bool, now: Date, calendar: Calendar = .current
    ) -> Int {
        guard wasRight else { return 1 }
        guard let standing else { return 2 }
        let wasDue = isDue(
            box: standing.box, reviewed: standing.reviewed, now: now, calendar: calendar)
        return wasDue ? min(standing.box + 1, days.count) : standing.box
    }

    /// `cards` in the order to study them on `now`'s day: the due ones
    /// first, those missed most lately (the lowest box) before the rest,
    /// then the new ones, then those not due yet. Each keeps its place in
    /// `cards` among its own.
    public static func studyOrder(
        _ cards: [Card], standings: [String: Standing], now: Date, calendar: Calendar = .current
    ) -> [Card] {
        let rank = { (card: Card) -> Int in
            guard let standing = standings[card.id] else { return days.count }
            let isDue = Self.isDue(
                box: standing.box, reviewed: standing.reviewed, now: now, calendar: calendar)
            return isDue ? min(max(standing.box, 1), days.count) - 1 : days.count + 1
        }
        return cards.enumerated()
            .sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }
            .map(\.element)
    }
}

extension Leitner {
    /// A person's answered cards, as read from the journal: unread until
    /// then, and when the read failed.
    public enum Standings: Equatable, Sendable {
        /// Not read: the boxes the cards are in aren't known.
        case unread
        /// Each answered card's standing, by card ID.
        case read([String: Standing])

        /// The standings known: none while unread.
        public var known: [String: Standing] {
            guard case .read(let standings) = self else { return [:] }
            return standings
        }

        /// The box `cardID` moves to, answered on `now`'s day; none while
        /// unread, as from no standing a card in the weekly box would go
        /// back to the first.
        public func box(
            afterAnswering cardID: String, wasRight: Bool, now: Date,
            calendar: Calendar = .current
        ) -> Int? {
            guard case .read(let standings) = self else { return nil }
            return Leitner.box(
                after: standings[cardID], wasRight: wasRight, now: now, calendar: calendar)
        }
    }
}
