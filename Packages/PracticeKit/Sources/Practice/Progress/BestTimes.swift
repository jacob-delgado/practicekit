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

    /// The fewest different days a slot's reps come from before it is
    /// named the time the person plays cleanest: one good evening is
    /// form, not a habit, and over 7 days every slot is one day.
    public static let daysToName = 3

    /// A weekday and part of the day: how many reps were played there,
    /// on how many days, how many clean, and how much cleaner than usual
    /// they went for what was played, as one rep at 100% says less than
    /// forty.
    public struct Slot: Equatable, Sendable {
        /// The reps played there.
        public let reps: Int
        /// How many of them were clean.
        public let cleanReps: Int
        /// How much cleaner than usual its reps went, −1 to 1: each rep, 1
        /// clean or 0, less its item's usual share clean, averaged. A
        /// slot of hard items alone isn't read as a bad time to practice.
        public let difference: Double
        /// The different days its reps were played on.
        public let days: Int
        /// How far from usual `difference` goes by chance alone, one
        /// standard deviation: √Σ u(1−u) over its reps, u each rep's
        /// item's usual share clean, over how many there are.
        public let chanceSpread: Double

        /// A slot of `reps` reps on `days` days, `cleanReps` clean,
        /// `difference` cleaner than usual for what was played, which
        /// chance alone moves `chanceSpread` either way.
        public init(
            reps: Int, cleanReps: Int, difference: Double, days: Int, chanceSpread: Double
        ) {
            self.reps = reps
            self.cleanReps = cleanReps
            self.difference = difference
            self.days = days
            self.chanceSpread = chanceSpread
        }

        /// How many of its reps what was played there usually goes clean:
        /// each rep's item's usual share, summed.
        public var usualCleanReps: Double {
            Double(cleanReps) - difference * Double(reps)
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
        var slotOf = SlotsByQuarterHour(calendar: calendar)
        let byItem = reps.map { (key: $0.key?.key ?? "", reps: $0.value) }
            .sorted { $0.key < $1.key }
        for (_, itemsReps) in byItem where !itemsReps.isEmpty {
            let usual = cleanShare(itemsReps)
            for rep in itemsReps {
                let slot = slotOf.value(at: rep.at)
                tallies[slot.weekday, default: [:]][slot.part, default: Tally()]
                    .add(rep, usual: usual, on: slot.day)
            }
        }
        return tallies.mapValues { parts in
            parts.mapValues {
                let reps = Double($0.reps)
                return Slot(
                    reps: $0.reps, cleanReps: $0.clean, difference: $0.difference / reps,
                    days: $0.days.count, chanceSpread: $0.variance.squareRoot() / reps)
            }
        }
    }

    /// The weekday and part of the day `grid` went cleanest past usual,
    /// of those that stand out on evidence (``standsOut(_:)``): nil when
    /// none does.
    public static func cleanest(
        in grid: [Int: [PartOfDay: Slot]]
    ) -> (weekday: Int, part: PartOfDay)? {
        let standingOut = grid.flatMap { weekday, parts in
            parts.map { (weekday: weekday, part: $0.key, slot: $0.value) }
        }
        .filter { standsOut($0.slot) }
        // The rest by more reps, then by the week's order, so a tie goes
        // the same way every launch.
        let best = standingOut.max {
            ($0.slot.difference, $0.slot.reps, -$0.weekday, -$0.part.rawValue)
                < ($1.slot.difference, $1.slot.reps, -$1.weekday, -$1.part.rawValue)
        }
        return best.map { ($0.weekday, $0.part) }
    }

    /// Whether `slot` went cleaner than usual on evidence: reps on
    /// `daysToName` days or more, `Noticed.repFloor` reps or more, as the
    /// other findings need, and cleaner than usual by `Noticed.gap`
    /// points and by twice what chance alone gives. The best of up to 28
    /// slots on 10 reps 10 points cleaner, the rule before, named a time
    /// for most players with no time of day cleaner than another.
    public static func standsOut(_ slot: Slot) -> Bool {
        slot.days >= daysToName && slot.reps >= Noticed.repFloor
            && slot.difference * 100 >= Double(Noticed.gap)
            && slot.difference >= 2 * slot.chanceSpread
    }

    /// The weekdays (1 is Sunday) in the order `calendar`'s weeks run,
    /// from the first day of the week the Mac is set to: the grid's
    /// columns, so they read as the app's other weeks do.
    public static func weekdays(in calendar: Calendar = .current) -> [Int] {
        (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
    }

    /// The slot of each moment, and its day, read once a quarter hour
    /// of the clock, whichever item's reps ask: a zone's offset and the
    /// moments it changes are whole quarter hours, so a quarter hour from
    /// the epoch's is in one hour of one day, wherever the Mac is. Over
    /// All, an hour read anew for each item a decade's reps are in took
    /// 40 ms a read; read once a quarter hour, 15 ms.
    private struct SlotsByQuarterHour {
        let calendar: Calendar
        private var known: [Int: SlotOf] = [:]

        init(calendar: Calendar) {
            self.calendar = calendar
        }

        mutating func value(at date: Date) -> SlotOf {
            let quarter = Int((date.timeIntervalSinceReferenceDate / 900).rounded(.down))
            if let slot = known[quarter] { return slot }
            let slot = SlotOf(
                weekday: calendar.component(.weekday, from: date),
                part: PartOfDay.of(hour: calendar.component(.hour, from: date)),
                day: DayNumber(date, in: calendar))
            known[quarter] = slot
            return slot
        }
    }

    /// The slot a rep is in, and its day.
    private struct SlotOf {
        let weekday: Int
        let part: PartOfDay
        let day: DayNumber
    }

    /// A slot's reps as they are added: how many, how many clean, their
    /// differences from their items' usual and its variance by chance,
    /// summed, and their days.
    private struct Tally {
        var reps = 0
        var clean = 0
        var difference = 0.0
        var variance = 0.0
        var days: Set<DayNumber> = []

        mutating func add(_ rep: Rep, usual: Double, on day: DayNumber) {
            reps += 1
            clean += rep.isClean ? 1 : 0
            difference += (rep.isClean ? 1 : 0) - usual
            variance += usual * (1 - usual)
            days.insert(day)
        }
    }

    private static func cleanShare(_ reps: [Rep]) -> Double {
        Double(reps.filter(\.isClean).count) / Double(reps.count)
    }
}
