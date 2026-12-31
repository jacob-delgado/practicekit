import Foundation
import PracticeVocabulary

/// When practice goes best: each weekday and part of the day, how clean its
/// reps were against how clean what was played usually goes. A slot with
/// no reps is nil (blank, not zero).
public enum BestTimes {
    /// Parts of the day, by the hour they start.
    public enum PartOfDay: Int, CaseIterable, Sendable {
        case morning = 5, afternoon = 12, evening = 17, lateNight = 22

        /// The part of the day `hour` falls in.
        public static func of(hour: Int) -> PartOfDay {
            switch hour {
            case 5..<12: .morning
            case 12..<17: .afternoon
            case 17..<22: .evening
            default: .lateNight
            }
        }
    }

    /// One rep: when it was played, and whether it was clean.
    public struct Rep: Sendable {
        /// When it was played.
        public let at: Date
        /// Whether it was clean.
        public let isClean: Bool

        /// A rep at `at`, clean or not.
        public init(at: Date, isClean: Bool) {
            self.at = at
            self.isClean = isClean
        }
    }

    /// The fewest slots with reps the grid is drawn from: three slots, a
    /// thin floor, could each be one evening's reps.
    public static let slotsToChart = 5

    /// The fewest reps a slot is said and colored in full from: one rep
    /// says little.
    public static let repsToSay = 10

    /// A weekday and part of the day: how many reps were played there,
    /// how many clean, and how much cleaner than usual they went for what
    /// was played, as one rep at 100% says less than forty.
    public struct Slot: Equatable, Sendable {
        /// The reps played there.
        public let reps: Int
        /// How many of them were clean.
        public let cleanReps: Int
        /// How much cleaner than usual its reps went, −1 to 1: each rep, 1
        /// clean or 0, less its item's usual share clean, averaged. A
        /// slot of hard items alone isn't read as a bad time to practice.
        public let difference: Double

        /// A slot of `reps` reps, `cleanReps` clean, `difference` cleaner
        /// than usual for what was played.
        public init(reps: Int, cleanReps: Int, difference: Double) {
            self.reps = reps
            self.cleanReps = cleanReps
            self.difference = difference
        }

        /// `difference`, drawn toward none under `repsToSay` reps by how
        /// few there are: what its color says, so a rep or two isn't
        /// colored as surely as forty.
        public var leaning: Double {
            difference * min(1, Double(reps) / Double(BestTimes.repsToSay))
        }
    }

    /// Each weekday (1 is Sunday) and part of the day with reps: how many,
    /// how many clean, and how much cleaner or less clean each rep there
    /// was than its item usually is. Slots with no reps are absent.
    /// `reps` are each item's, nil's those of none of the items (a plain
    /// loop), all of which count as one: gathered by item as they are
    /// read, a stretch at a time, as an item compared or hashed for each
    /// of a decade's reps took the main actor a twentieth of a second.
    /// Summed item by item in the items' order, never a dictionary's,
    /// which changes from launch to launch, and the last bits of a sum
    /// with it.
    public static func grid(
        _ reps: [PracticeItem?: [Rep]], calendar: Calendar = .current
    ) -> [Int: [PartOfDay: Slot]] {
        var tallies: [Int: [PartOfDay: Tally]] = [:]
        var slotOf = OncePer(.hour, in: calendar) { date in
            (
                calendar.component(.weekday, from: date),
                PartOfDay.of(hour: calendar.component(.hour, from: date))
            )
        }
        let byItem = reps.map { (key: $0.key?.key ?? "", reps: $0.value) }
            .sorted { $0.key < $1.key }
        for (_, itemsReps) in byItem where !itemsReps.isEmpty {
            let usual = cleanShare(itemsReps)
            for rep in itemsReps {
                let (weekday, part) = slotOf.value(at: rep.at)
                tallies[weekday, default: [:]][part, default: Tally()].add(rep, usual: usual)
            }
        }
        return tallies.mapValues { parts in
            parts.mapValues {
                Slot(
                    reps: $0.reps, cleanReps: $0.clean, difference: $0.difference / Double($0.reps))
            }
        }
    }

    /// The weekday and part of the day `grid` went cleanest past usual,
    /// of those with `repsToSay` reps or more and at least `Noticed.gap`
    /// points cleaner than usual: nil when none stands out so.
    public static func cleanest(
        in grid: [Int: [PartOfDay: Slot]]
    ) -> (weekday: Int, part: PartOfDay)? {
        let standingOut = grid.flatMap { weekday, parts in
            parts.map { (weekday: weekday, part: $0.key, slot: $0.value) }
        }
        .filter {
            $0.slot.reps >= repsToSay && $0.slot.difference * 100 >= Double(Noticed.gap)
        }
        // The rest by more reps, then by the week's order, so a tie goes
        // the same way every launch.
        let best = standingOut.max {
            ($0.slot.difference, $0.slot.reps, -$0.weekday, -$0.part.rawValue)
                < ($1.slot.difference, $1.slot.reps, -$1.weekday, -$1.part.rawValue)
        }
        return best.map { ($0.weekday, $0.part) }
    }

    /// The weekdays (1 is Sunday) in the order `calendar`'s weeks run,
    /// from the first day of the week the Mac is set to: the grid's
    /// columns, so they read as the app's other weeks do.
    public static func weekdays(in calendar: Calendar = .current) -> [Int] {
        (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
    }

    /// A slot's reps as they are added: how many, how many clean, and
    /// their differences from their items' usual, summed.
    private struct Tally {
        var reps = 0
        var clean = 0
        var difference = 0.0

        mutating func add(_ rep: Rep, usual: Double) {
            reps += 1
            clean += rep.isClean ? 1 : 0
            difference += (rep.isClean ? 1 : 0) - usual
        }
    }

    private static func cleanShare(_ reps: [Rep]) -> Double {
        Double(reps.filter(\.isClean).count) / Double(reps.count)
    }
}
