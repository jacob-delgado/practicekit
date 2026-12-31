import Foundation
import PracticeVocabulary

/// When practice goes best: each weekday and part of the day, how clean its
/// reps were for what was played. A slot with no practice is nil (blank,
/// not zero).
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

    /// A weekday and part of the day: how clean its reps went, and how
    /// many there were, as one rep at 100% says less than forty.
    public struct Slot: Equatable, Sendable {
        /// How clean, 0 to 1, for what was played.
        public let clean: Double
        /// The reps played there.
        public let reps: Int

        /// A slot of `reps` reps, `clean` clean.
        public init(clean: Double, reps: Int) {
            self.clean = clean
            self.reps = reps
        }
    }

    /// Each weekday (1 is Sunday) and part of the day with reps: how clean
    /// it went, 0 to 1, the share of all reps clean moved by how much
    /// cleaner or less clean each rep there was than its item usually is,
    /// and how many reps. A slot of hard items alone isn't read as a bad
    /// time to practice. Slots with no reps are absent. `reps` are each
    /// item's, nil's those of none of the items (a plain loop), all of
    /// which count as one: gathered by item as they are read, a stretch
    /// at a time, as an item compared or hashed for each of a decade's
    /// reps took the main actor a twentieth of a second.
    public static func grid(
        _ reps: [PracticeItem?: [Rep]], calendar: Calendar = .current
    ) -> [Int: [PartOfDay: Slot]] {
        let all = reps.values.reduce(into: (reps: 0, clean: 0)) { all, itemsReps in
            all.reps += itemsReps.count
            all.clean += itemsReps.count { $0.isClean }
        }
        guard all.reps > 0 else { return [:] }
        let overall = Double(all.clean) / Double(all.reps)
        var slots: [Int: [PartOfDay: [Double]]] = [:]
        var slotOf = OncePer(.hour, in: calendar) { date in
            (
                calendar.component(.weekday, from: date),
                PartOfDay.of(hour: calendar.component(.hour, from: date))
            )
        }
        for itemsReps in reps.values where !itemsReps.isEmpty {
            let usual = cleanShare(itemsReps)
            for rep in itemsReps {
                let (weekday, part) = slotOf.value(at: rep.at)
                slots[weekday, default: [:]][part, default: []].append(
                    (rep.isClean ? 1 : 0) - usual)
            }
        }
        return slots.mapValues { parts in
            parts.mapValues { differences in
                let moved = overall + differences.reduce(0, +) / Double(differences.count)
                return Slot(clean: min(max(moved, 0), 1), reps: differences.count)
            }
        }
    }

    /// The weekdays (1 is Sunday) in the order `calendar`'s weeks run,
    /// from the first day of the week the Mac is set to: the grid's
    /// columns, so they read as the app's other weeks do.
    public static func weekdays(in calendar: Calendar = .current) -> [Int] {
        (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
    }

    private static func cleanShare(_ reps: [Rep]) -> Double {
        Double(reps.filter(\.isClean).count) / Double(reps.count)
    }
}
