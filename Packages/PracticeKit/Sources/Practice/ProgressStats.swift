import Foundation
import PracticeVocabulary

/// Whether a measure is getting better (docs/design.md, *Progress*): the
/// last 7 days against the 30 before them, judged against the person's
/// own normal ups and downs.
public enum Trend: Equatable, Sendable {
    /// More than twice the usual spread above what came before.
    case clearlyBetter
    /// More than the usual spread above.
    case better
    /// Within the usual ups and downs.
    case aboutTheSame
    /// More than the usual spread below: said plainly, not hidden.
    case lower
    /// Below the evidence floor: too few days to say.
    case notEnoughYet

    /// The fewest recent and earlier values a verdict needs.
    public static let floor = (recent: 3, before: 5)

    /// The verdict for `recent` values (the last 7 days) against `before`
    /// (the 30 days before them); higher is better.
    public static func compare(recent: [Double], before: [Double]) -> Trend {
        guard recent.count >= floor.recent, before.count >= floor.before else {
            return .notEnoughYet
        }
        let mean = before.reduce(0, +) / Double(before.count)
        let variance =
            before.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(before.count - 1)
        // A spread of zero would make any change "clearly" so; 2% of the
        // mean is the smallest ups and downs taken as normal.
        let spread = max(variance.squareRoot(), abs(mean) * 0.02, 1e-9)
        let change = (recent.reduce(0, +) / Double(recent.count) - mean) / spread
        switch change {
        case 2...: return .clearlyBetter
        case 1..<2: return .better
        case ..<(-1): return .lower
        default: return .aboutTheSame
        }
    }
}

/// What two of the measures of getting better compare (docs/design.md,
/// *Progress*), made comparable from day to day.
public enum GettingBetter {
    /// One answer to a flash card.
    public struct Answer: Sendable {
        /// The card.
        public let cardID: String
        /// When.
        public let at: Date
        /// Whether it was right.
        public let wasRight: Bool

        /// `cardID` answered at `date`, right or not.
        public init(cardID: String, at date: Date, wasRight: Bool) {
            self.cardID = cardID
            at = date
            self.wasRight = wasRight
        }
    }

    /// Each item's numbers in `recent` and `before` as a share of that
    /// item's average before, so items of different sizes count alike: a
    /// scale's best clean tempo at 60 BPM and a song's at 120, or a hard
    /// chord change's 8 a minute and an easy one's 20. Only items in both
    /// spans count, so a new one can't read as an old one getting worse.
    public static func sharesOfOwnAverage<Item: Hashable>(
        recent: [Item: [Int]], before: [Item: [Int]]
    ) -> (recent: [Double], before: [Double]) {
        var shares = (recent: [Double](), before: [Double]())
        for (item, earlier) in before where !earlier.isEmpty {
            guard let later = recent[item], !later.isEmpty else { continue }
            let usual = Double(earlier.reduce(0, +)) / Double(earlier.count)
            guard usual > 0 else { continue }
            shares.before += earlier.map { Double($0) / usual }
            shares.recent += later.map { Double($0) / usual }
        }
        return shares
    }

    /// Each day's share of cards right the first time they came up that
    /// day, oldest day first; a card's later tries that day don't count.
    public static func rightFirstTime(_ answers: [Answer], calendar: Calendar) -> [Double] {
        let byDay = Dictionary(grouping: answers) { calendar.startOfDay(for: $0.at) }
        return byDay.keys.sorted().compactMap { day in
            var seen = Set<String>()
            let firsts = (byDay[day] ?? []).sorted { $0.at < $1.at }.filter {
                seen.insert($0.cardID).inserted
            }
            guard !firsts.isEmpty else { return nil }
            return Double(firsts.filter(\.wasRight).count) / Double(firsts.count)
        }
    }
}

/// Days in a row by the method's rule: one day off a week is fine, and a
/// second within seven days of it ends the run.
public enum Streak {
    /// The current run of practice days and the longest ever; both count
    /// practice days, not calendar days. Today isn't missed until it ends.
    public static func days(
        practiced: Set<Date>, today: Date, calendar: Calendar = .current
    ) -> (current: Int, longest: Int) {
        let days = Set(practiced.map { calendar.startOfDay(for: $0) })
        let today = calendar.startOfDay(for: today)
        guard var day = days.min() else { return (0, 0) }
        var run = 0
        var longest = 0
        var lastMissed: Date?
        while day <= today {
            if days.contains(day) {
                run += 1
                longest = max(longest, run)
            } else if day < today, run > 0 {
                if let lastMissed, Self.days(from: lastMissed, to: day, calendar) < 7 {
                    run = 0
                }
                lastMissed = run > 0 ? day : nil
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return (run, longest)
    }

    private static func days(from start: Date, to end: Date, _ calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: start, to: end).day ?? 0
    }
}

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

    /// One rep: when it was played, whether it was clean, and what of.
    public struct Rep: Sendable {
        /// When it was played.
        public let at: Date
        /// Whether it was clean.
        public let isClean: Bool
        /// What it was of; nil for none of the items (a plain loop), all
        /// of which count as one.
        public let item: PracticeItem?

        /// A rep of `item` at `at`, clean or not.
        public init(at: Date, isClean: Bool, item: PracticeItem? = nil) {
            self.at = at
            self.isClean = isClean
            self.item = item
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
    /// time to practice. Slots with no reps are absent.
    public static func grid(
        _ reps: [Rep], calendar: Calendar = .current
    ) -> [Int: [PartOfDay: Slot]] {
        guard !reps.isEmpty else { return [:] }
        let usual = Dictionary(grouping: reps, by: \.item).mapValues(cleanShare)
        let overall = cleanShare(reps)
        var slots: [Int: [PartOfDay: [Double]]] = [:]
        for rep in reps {
            let weekday = calendar.component(.weekday, from: rep.at)
            let part = PartOfDay.of(hour: calendar.component(.hour, from: rep.at))
            let difference = (rep.isClean ? 1 : 0) - (usual[rep.item] ?? overall)
            slots[weekday, default: [:]][part, default: []].append(difference)
        }
        return slots.mapValues { parts in
            parts.mapValues { differences in
                let moved = overall + differences.reduce(0, +) / Double(differences.count)
                return Slot(clean: min(max(moved, 0), 1), reps: differences.count)
            }
        }
    }

    private static func cleanShare(_ reps: [Rep]) -> Double {
        Double(reps.filter(\.isClean).count) / Double(reps.count)
    }
}

extension StepPace {
    /// How many steps went at each pace, from planned and actual seconds.
    public static func counts(_ steps: [(planned: Double, actual: Double)]) -> [StepPace: Int] {
        Dictionary(
            steps.map { (of(planned: $0.planned, actual: $0.actual), 1) }, uniquingKeysWith: +)
    }
}

/// Plain findings for Progress's "What we noticed" (docs/design.md,
/// *Progress*): each compares the share of clean reps two ways and says so
/// only when both sides have enough reps and the gap is worth saying, with
/// what it is built from.
public enum Noticed {
    /// Fewest reps on each side before a comparison is said.
    public static let repFloor = 20
    /// Fewest cold runs on each side: there is one a song step, so fewer.
    public static let coldRunFloor = 6
    /// Smallest gap in clean share worth saying, in percentage points.
    public static let gap = 10

    /// One rep: when, whether clean, and whether it was the cold run.
    public struct Rep: Sendable {
        /// When it was played.
        public let at: Date
        /// Whether it was clean.
        public let isClean: Bool
        /// Whether it was the step's first try, before warming up.
        public let isColdRun: Bool

        /// A rep at `at`.
        public init(at: Date, isClean: Bool, isColdRun: Bool) {
            self.at = at
            self.isClean = isClean
            self.isColdRun = isColdRun
        }
    }

    /// Late at night (10 PM to 5 AM) against the rest of the day.
    public static func lateNights(_ reps: [Rep], calendar: Calendar = .current) -> String? {
        let warm = reps.filter { !$0.isColdRun }
        let late = warm.filter {
            BestTimes.PartOfDay.of(hour: calendar.component(.hour, from: $0.at)) == .lateNight
        }
        let rest = warm.filter {
            BestTimes.PartOfDay.of(hour: calendar.component(.hour, from: $0.at)) != .lateNight
        }
        guard let (lateShare, restShare) = compare(late, rest, floor: repFloor) else { return nil }
        return
            "Late at night, \(lateShare)% of your reps are clean, against \(restShare)% the rest of the day (from \(late.count) late reps and \(rest.count) others)."
    }

    /// Cold runs after two or more days off against after a day or less.
    /// A practice day is one with any rep; the first has no break to measure.
    public static func breaks(_ reps: [Rep], calendar: Calendar = .current) -> String? {
        let days = Set(reps.map { calendar.startOfDay(for: $0.at) }).sorted()
        var daysSince: [Date: Int] = [:]
        for (earlier, day) in zip(days, days.dropFirst()) {
            daysSince[day] = calendar.dateComponents([.day], from: earlier, to: day).day
        }
        let cold = reps.filter(\.isColdRun)
        let apart = cold.filter { (daysSince[calendar.startOfDay(for: $0.at)] ?? 0) >= 3 }
        let close = cold.filter {
            (1...2).contains(daysSince[calendar.startOfDay(for: $0.at)] ?? 0)
        }
        guard let (apartShare, closeShare) = compare(apart, close, floor: coldRunFloor) else {
            return nil
        }
        return
            "After two or more days off, \(apartShare)% of your cold runs are clean, against \(closeShare)% after a day or less (from \(apart.count) and \(close.count) cold runs)."
    }

    /// The week after each lesson day against the week before it.
    public static func lessons(
        _ reps: [Rep], lessonDays: [Date], calendar: Calendar = .current
    ) -> String? {
        let warm = reps.filter { !$0.isColdRun }
        var before: [Rep] = []
        var after: [Rep] = []
        for lesson in lessonDays.map(calendar.startOfDay) {
            guard let weekBefore = calendar.date(byAdding: .day, value: -7, to: lesson),
                let dayAfter = calendar.date(byAdding: .day, value: 1, to: lesson),
                let weekAfter = calendar.date(byAdding: .day, value: 8, to: lesson)
            else { continue }
            before += warm.filter { $0.at >= weekBefore && $0.at < lesson }
            after += warm.filter { $0.at >= dayAfter && $0.at < weekAfter }
        }
        guard let (afterShare, beforeShare) = compare(after, before, floor: repFloor) else {
            return nil
        }
        return
            "In the week after a lesson, \(afterShare)% of your reps are clean, against \(beforeShare)% in the week before (from \(after.count) and \(before.count) reps)."
    }

    /// How long before and after slowing down counts as "just".
    public static let slowDownWindow: TimeInterval = 10 * 60

    /// The minutes after each time the person slowed down against the
    /// minutes just before.
    public static func slowingDown(_ reps: [Rep], slowDowns: [Date]) -> String? {
        let warm = reps.filter { !$0.isColdRun }
        var before: [Rep] = []
        var after: [Rep] = []
        for slowed in slowDowns {
            before += warm.filter { $0.at >= slowed - slowDownWindow && $0.at < slowed }
            after += warm.filter { $0.at >= slowed && $0.at < slowed + slowDownWindow }
        }
        guard let (afterShare, beforeShare) = compare(after, before, floor: repFloor) else {
            return nil
        }
        return
            "After slowing down, \(afterShare)% of your reps were clean, against \(beforeShare)% in the minutes before (from \(after.count) and \(before.count) reps)."
    }

    /// Both sides' clean shares in whole percent, when each has `floor` reps
    /// and they differ by at least ``gap`` points.
    private static func compare(_ first: [Rep], _ second: [Rep], floor: Int) -> (Int, Int)? {
        guard first.count >= floor, second.count >= floor else { return nil }
        let share = { (reps: [Rep]) in
            Int((Double(reps.filter(\.isClean).count) / Double(reps.count) * 100).rounded())
        }
        let (one, two) = (share(first), share(second))
        return abs(one - two) >= gap ? (one, two) : nil
    }
}
