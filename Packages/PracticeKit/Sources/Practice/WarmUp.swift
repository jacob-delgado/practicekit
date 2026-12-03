import Foundation

/// A finger on a fret: where the warm-up asks for it.
public struct FretNote: Equatable, Sendable, Hashable {
    /// The string, 1 (high E) to 6 (low E).
    public let string: Int
    /// The fret, 1 and up.
    public let fret: Int
    /// The fretting finger, 1 (index) to 4 (little).
    public let finger: Int

    /// Finger `finger` on fret `fret` of string `string`.
    public init(string: Int, fret: Int, finger: Int) {
        self.string = string
        self.fret = fret
        self.finger = finger
    }
}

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
    /// independence, spider, finger order, independence, loosening. Finger
    /// orders and lifted fingers move on each time they come round.
    public static func exercise(on date: Date, calendar: Calendar = .current) -> WarmUp {
        let start = calendar.startOfDay(for: Date(timeIntervalSince1970: 0))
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
                "Play frets 5 to 8 with fingers in the order \(order.map(String.init).joined(separator: "-")) on each string.",
                "It's done when every note is even at \(Self.tempoBPM) BPM.",
            ]
        case .independence(let finger):
            [
                "Put all four fingers down on the G string, frets 5 to 8.",
                "Lift finger \(finger) and put it back while the other three stay down. Slowly.",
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
