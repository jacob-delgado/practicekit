import Foundation
import Theory

/// The warm-up's exercise for a day, from the weekly rotation
/// (docs/design.md, *Guided step views*): the hands, not a scale, and never
/// a speed test.
public enum WarmUp: Equatable, Sendable {
    /// Each finger on its own fret, 5 to 8, across all six strings and back.
    case spider
    /// The four fingers in one order, a different order each time.
    case fingerOrder([Int])
    /// All four fingers down on one string; one lifts while the rest stay.
    case independence(lifting: Int)
    /// Day 7: loosen up and check for tension; nothing to play fast.
    case loosening

    /// The tempo it is played at, with two notes per click where it is
    /// played at all.
    public static let tempoBPM = 60

    /// Every order of the four fingers, starting with the plain 1-2-3-4.
    public static let fingerOrders: [[Int]] = permutations([1, 2, 3, 4])

    /// The exercise for `date`: a seven-day cycle of spider, finger order,
    /// independence, spider, finger order, independence, loosening, the
    /// loosening on Wednesdays in every time zone. Finger orders and lifted
    /// fingers move on each time they come round.
    public static func exercise(on date: Date, calendar: Calendar = .current) -> WarmUp {
        // The first day of 1970 in `calendar`'s time zone: the instant 1970
        // began in UTC falls on the last day of 1969 west of Greenwich. A
        // Gregorian 1970, as the Buddhist, Japanese or Hebrew year 1970 is
        // another time.
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let start =
            gregorian.date(from: DateComponents(year: 1970, month: 1, day: 1))
            ?? Date(timeIntervalSince1970: 0)
        let days =
            calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: date)).day
            ?? 0
        let day = ((days % 7) + 7) % 7
        let round = (days - day) / 7 * 2 + (day < 3 ? 0 : 1)
        switch day {
        case 0, 3: return .spider
        case 1, 4: return .fingerOrder(fingerOrders[((round % 24) + 24) % 24])
        case 2, 5: return .independence(lifting: ((round % 4) + 4) % 4 + 1)
        default: return .loosening
        }
    }

    /// The exercise as the journal keeps it beside the warm-up step:
    /// "spider", "fingerOrder-2-1-3-4", "independence-3", "loosening".
    public var id: String {
        switch self {
        case .spider: "spider"
        case .fingerOrder(let order):
            (["fingerOrder"] + order.map(String.init)).joined(separator: "-")
        case .independence(let finger): "independence-\(finger)"
        case .loosening: "loosening"
        }
    }

    /// The exercise `id` names, as ``id`` writes it; nil for an id that
    /// names none the rotation deals.
    public init?(id: String) {
        let parts = id.split(separator: "-", omittingEmptySubsequences: false)
        let numbers = parts.dropFirst().compactMap { Int($0) }
        guard numbers.count == parts.count - 1 else { return nil }
        switch (parts.first, numbers.count) {
        case ("spider", 0): self = .spider
        case ("loosening", 0): self = .loosening
        case ("fingerOrder", _) where Self.fingerOrders.contains(numbers):
            self = .fingerOrder(numbers)
        case ("independence", 1) where (1...4).contains(numbers[0]):
            self = .independence(lifting: numbers[0])
        default: return nil
        }
    }

    /// The exercise's name.
    public var title: String {
        switch self {
        case .spider: "Spider"
        case .fingerOrder(let order):
            "Finger order \(order.map(String.init).joined(separator: "-"))"
        case .independence(let finger): "Finger independence: lift finger \(finger)"
        case .loosening: "Loosen up"
        }
    }

    /// How fast, or not: the tempo where there is a click, with what goes
    /// on each one.
    public var pace: String {
        switch self {
        case .spider, .fingerOrder:
            "Not a speed test: two notes per click at \(Self.tempoBPM) BPM, even and relaxed."
        case .independence:
            "Not a speed test: lift on one click and put it back on the next, at \(Self.tempoBPM) BPM."
        case .loosening:
            "No click today: loosen up and check for tension."
        }
    }

    /// What to do, step by step.
    public var instructions: [String] {
        switch self {
        case .spider:
            [
                "One finger per fret, frets 5 to 8, from the low E string to the high E and back.",
                "Two notes per click at \(Self.tempoBPM) BPM. Keep each finger close to the string.",
            ]
        case .fingerOrder(let order):
            [
                "Play frets \(order.map { String(4 + $0) }.joined(separator: ", ")) (fingers \(order.map(String.init).joined(separator: "-"))) on each string, from the low E string to the high E and back.",
                "It's done when every note is even, two notes per click at \(Self.tempoBPM) BPM.",
            ]
        case .independence(let finger):
            [
                "Put all four fingers down on the G string, frets 5 to 8.",
                "Lift finger \(finger) on one click and put it back on the next, while the other three stay down. "
                    + (finger == 3
                        ? "Finger 3, the ring finger, is the hardest to lift: a small lift is enough; don't force it."
                        : "A small lift is enough; don't force it."),
            ]
        case .loosening:
            [
                "Shake out your hands and roll your shoulders.",
                "Hold each chord shape you know lightly for a few seconds, then let go.",
                "Check for tension: jaw, shoulders, thumb. Let it go before you play.",
            ]
        }
    }

    /// Where the fingers go, in playing order, for the fretboard.
    public var notes: [FretNote] {
        switch self {
        case .spider:
            (1...6).reversed().flatMap { string in
                (1...4).map { FretNote(string: string, fret: 4 + $0, finger: $0) }
            }
        case .fingerOrder(let order):
            (1...6).reversed().flatMap { string in
                order.map { FretNote(string: string, fret: 4 + $0, finger: $0) }
            }
        case .independence:
            (1...4).map { FretNote(string: 3, fret: 4 + $0, finger: $0) }
        case .loosening:
            []
        }
    }

    /// The finger the exercise lifts, among its notes, drawn apart from
    /// those that stay down: independence's; none for another.
    public var lifted: FretNote? {
        guard case .independence(let finger) = self else { return nil }
        return notes.first { $0.finger == finger }
    }

    /// The closing check every warm-up ends with.
    public static let pressureCheck =
        "Last, the least pressure that rings: play one note, ease off until it buzzes, then press just enough for it to ring clean."

    private static func permutations(_ items: [Int]) -> [[Int]] {
        guard items.count > 1 else { return [items] }
        return items.flatMap { first in
            permutations(items.filter { $0 != first }).map { [first] + $0 }
        }
    }
}
