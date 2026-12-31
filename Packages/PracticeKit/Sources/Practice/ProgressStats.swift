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

    /// Each day's tempos held in `recent` and `before`, each as a share
    /// of its item's average before, averaged over the day's items: a
    /// value a day, oldest day first, so the evidence floor counts days,
    /// and a song, its verse and a scale held in one evening are one day
    /// of practice, as design.md counts them. Only items held in both
    /// spans count. Summed in a fixed order, so a figure at an exact half
    /// rounds alike every launch.
    public static func dailySharesOfOwnAverage<Item: Hashable>(
        recent: [Item: [DayNumber: Int]], before: [Item: [DayNumber: Int]]
    ) -> (recent: [Double], before: [Double]) {
        var recentDays: [DayNumber: [Double]] = [:]
        var beforeDays: [DayNumber: [Double]] = [:]
        for (item, earlier) in before where !earlier.isEmpty {
            guard let later = recent[item], !later.isEmpty else { continue }
            let usual = Double(earlier.values.reduce(0, +)) / Double(earlier.count)
            guard usual > 0 else { continue }
            for (day, tempo) in earlier {
                beforeDays[day, default: []].append(Double(tempo) / usual)
            }
            for (day, tempo) in later { recentDays[day, default: []].append(Double(tempo) / usual) }
        }
        let eachDay = { (days: [DayNumber: [Double]]) in
            days.sorted { $0.key < $1.key }.map {
                $0.value.sorted().reduce(0, +) / Double($0.value.count)
            }
        }
        return (eachDay(recentDays), eachDay(beforeDays))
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
        var days = OncePer(.day, in: calendar) { calendar.startOfDay(for: $0) }
        let byDay = Dictionary(grouping: answers) { days.value(at: $0.at) }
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
    /// The current run of practice days and the longest ever, as of
    /// `today`, or of the newest day practiced when that is later, as a
    /// day kept where a session began can be after today's here, once a
    /// flight west crossed the date line; both count practice days, not
    /// calendar days. Today isn't missed until it ends.
    public static func days(
        practiced: Set<DayNumber>, today: DayNumber
    ) -> (current: Int, longest: Int) {
        let days = Set(practiced.map(\.rawValue))
        guard let first = days.min(), let newest = days.max() else { return (0, 0) }
        let last = max(today.rawValue, newest)
        var run = 0
        var longest = 0
        var lastMissed: Int?
        for day in first...last {
            if days.contains(day) {
                run += 1
                longest = max(longest, run)
            } else if day < last, run > 0 {
                if let lastMissed, day - lastMissed < 7 {
                    run = 0
                }
                lastMissed = run > 0 ? day : nil
            }
        }
        return (run, longest)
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

    /// One rep: when, on which day, whether clean, and whether it was the
    /// cold run.
    public struct Rep: Sendable {
        /// When it was played.
        public let at: Date
        /// The day it counts for: its session's, the day that began where
        /// it began.
        public let day: DayNumber
        /// Whether it was clean.
        public let isClean: Bool
        /// Whether it was the step's first try, before warming up.
        public let isColdRun: Bool

        /// A rep at `at`, in a session on `day`.
        public init(at: Date, day: DayNumber, isClean: Bool, isColdRun: Bool) {
            self.at = at
            self.day = day
            self.isClean = isClean
            self.isColdRun = isColdRun
        }
    }

    /// Late at night (10 PM to 5 AM) against the rest of the day.
    public static func lateNights(_ reps: [Rep], calendar: Calendar = .current) -> String? {
        var partOf = OncePer(.hour, in: calendar) {
            BestTimes.PartOfDay.of(hour: calendar.component(.hour, from: $0))
        }
        var late = Tally()
        var rest = Tally()
        for rep in reps where !rep.isColdRun {
            if partOf.value(at: rep.at) == .lateNight {
                late.add(rep)
            } else {
                rest.add(rep)
            }
        }
        guard let (lateShare, restShare) = compare(late, rest, floor: repFloor) else { return nil }
        return
            "Late at night, \(lateShare)% of your reps are clean, against \(restShare)% the rest of the day (from \(late.reps) late reps and \(rest.reps) others)."
    }

    /// Cold runs after two or more days off against after a day or less.
    /// A practice day is one with any rep; the first has no break to measure.
    public static func breaks(_ reps: [Rep]) -> String? {
        let days = Set(reps.map(\.day)).sorted()
        var daysSince: [DayNumber: Int] = [:]
        for (earlier, day) in zip(days, days.dropFirst()) {
            daysSince[day] = day.rawValue - earlier.rawValue
        }
        let cold = reps.filter(\.isColdRun)
        let apart = Tally(cold.filter { (daysSince[$0.day] ?? 0) >= 3 })
        let close = Tally(cold.filter { (1...2).contains(daysSince[$0.day] ?? 0) })
        guard let (apartShare, closeShare) = compare(apart, close, floor: coldRunFloor) else {
            return nil
        }
        return
            "After two or more days off, \(apartShare)% of your cold runs are clean, against \(closeShare)% after a day or less (from \(apart.reps) and \(close.reps) cold runs)."
    }

    /// The week after each lesson day against the week before it. A day
    /// in the weeks of two lessons counts for each.
    public static func lessons(_ reps: [Rep], lessonDays: [DayNumber]) -> String? {
        // Each day's reps tallied once: every lesson filtering every rep
        // took the main actor a tenth of a second over a decade's All.
        var byDay: [Int: Tally] = [:]
        for rep in reps where !rep.isColdRun { byDay[rep.day.rawValue, default: Tally()].add(rep) }
        let onDays = { (days: Range<Int>) in
            days.reduce(into: Tally()) { tally, day in tally.add(byDay[day] ?? Tally()) }
        }
        var before = Tally()
        var after = Tally()
        for lesson in lessonDays.map(\.rawValue) {
            before.add(onDays(lesson - 7..<lesson))
            after.add(onDays(lesson + 1..<lesson + 8))
        }
        guard let (afterShare, beforeShare) = compare(after, before, floor: repFloor) else {
            return nil
        }
        return
            "In the week after a lesson, \(afterShare)% of your reps are clean, against \(beforeShare)% in the week before (from \(after.reps) and \(before.reps) reps)."
    }

    /// How long before and after slowing down counts as "just".
    public static let slowDownWindow: TimeInterval = 10 * 60

    /// The minutes after each time the person slowed down against the
    /// minutes just before. A rep in the minutes of two slow-downs counts
    /// for each.
    public static func slowingDown(_ reps: [Rep], slowDowns: [Date]) -> String? {
        // The warm reps in time order, each window two searches of them:
        // every slow-down filtering every rep took the main actor nearly
        // three seconds over a decade's All.
        let warm = RepsInTime(reps.filter { !$0.isColdRun })
        var before = Tally()
        var after = Tally()
        for slowed in slowDowns {
            before.add(warm.tally(from: slowed - slowDownWindow, to: slowed))
            after.add(warm.tally(from: slowed, to: slowed + slowDownWindow))
        }
        guard let (afterShare, beforeShare) = compare(after, before, floor: repFloor) else {
            return nil
        }
        return
            "After slowing down, \(afterShare)% of your reps were clean, against \(beforeShare)% in the minutes before (from \(after.reps) and \(before.reps) reps)."
    }

    /// Both sides' clean shares in whole percent, when each has `floor` reps
    /// and they differ by at least ``gap`` points.
    private static func compare(_ first: Tally, _ second: Tally, floor: Int) -> (Int, Int)? {
        guard first.reps >= floor, second.reps >= floor else { return nil }
        let (one, two) = (first.cleanPercent, second.cleanPercent)
        return abs(one - two) >= gap ? (one, two) : nil
    }

    /// How many reps, and how many of them clean.
    private struct Tally {
        var reps = 0
        var clean = 0

        init() {}

        init(reps: Int, clean: Int) {
            self.reps = reps
            self.clean = clean
        }

        init(_ reps: [Rep]) {
            for rep in reps { add(rep) }
        }

        /// The share clean, in whole percent.
        var cleanPercent: Int { Int((Double(clean) / Double(reps) * 100).rounded()) }

        mutating func add(_ rep: Rep) {
            reps += 1
            if rep.isClean { clean += 1 }
        }

        mutating func add(_ other: Tally) {
            reps += other.reps
            clean += other.clean
        }
    }

    /// Reps in the order they were played, with how many were clean before
    /// each, to tally any stretch of time in two searches.
    private struct RepsInTime {
        private let times: [Date]
        /// How many reps before each index were clean; one more than
        /// `times`, the last all of them.
        private let cleanBefore: [Int]

        init(_ reps: [Rep]) {
            let sorted = reps.sorted { $0.at < $1.at }
            times = sorted.map(\.at)
            var clean = 0
            cleanBefore =
                [0]
                + sorted.map { rep in
                    if rep.isClean { clean += 1 }
                    return clean
                }
        }

        /// The reps played from `start` until `end`, `end` itself not.
        func tally(from start: Date, to end: Date) -> Tally {
            let (first, past) = (firstIndex(atOrAfter: start), firstIndex(atOrAfter: end))
            guard past > first else { return Tally() }
            return Tally(reps: past - first, clean: cleanBefore[past] - cleanBefore[first])
        }

        private func firstIndex(atOrAfter date: Date) -> Int {
            var (low, high) = (0, times.count)
            while low < high {
                let middle = (low + high) / 2
                if times[middle] < date { low = middle + 1 } else { high = middle }
            }
            return low
        }
    }
}

/// What `read` says of a time in a calendar, read once a span of
/// `component` of times in a row (an hour, a day) and between the zone's
/// changes of offset, where it says the same of every time: read for
/// each of a decade's reps or answers, the calendar took the main actor
/// tens of milliseconds.
private struct OncePer<Value> {
    private let component: Calendar.Component
    private let calendar: Calendar
    private let read: (Date) -> Value
    /// The span the last time read was in, and what `read` said of it.
    private var last: (span: DateInterval, value: Value)?

    /// `read`, once a span of `component` in `calendar`.
    init(_ component: Calendar.Component, in calendar: Calendar, read: @escaping (Date) -> Value) {
        self.component = component
        self.calendar = calendar
        self.read = read
    }

    /// What `read` says of `date`.
    mutating func value(at date: Date) -> Value {
        if let last, date >= last.span.start, date < last.span.end { return last.value }
        let value = read(date)
        last = calendar.dateInterval(of: component, for: date).map {
            (clipped($0, at: date), value)
        }
        return value
    }

    /// `span` cut at a change of the zone's offset inside it, to the side
    /// `date` is on: the calendar's hour runs an hour on from the hour's
    /// start, past a change off the hour (Pyongyang's half hour in 2018),
    /// after which the calendar says another hour, or day.
    private func clipped(_ span: DateInterval, at date: Date) -> DateInterval {
        guard let change = calendar.timeZone.nextDaylightSavingTimeTransition(after: span.start),
            change < span.end
        else { return span }
        return change > date
            ? DateInterval(start: span.start, end: change)
            : DateInterval(start: change, end: span.end)
    }
}
