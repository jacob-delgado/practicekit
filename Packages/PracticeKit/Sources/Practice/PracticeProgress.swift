/// Whether practice on an item is moving (docs/design.md, *Struggling
/// help*: no progress for 5 practice days means drop back and rebuild).
public enum PracticeProgress {
    /// Whether `reps` (clean or not, in order) passed: `rules.cleanToPass`
    /// clean in a row.
    public static func passed(_ reps: [Bool], rules: PracticeRules = PracticeRules()) -> Bool {
        var run = 0
        for isClean in reps {
            run = isClean ? run + 1 : 0
            if run >= rules.cleanToPass { return true }
        }
        return false
    }

    /// Whether an item is stuck: its last `rules.stuckDays` practice days,
    /// oldest first in `passedByDay`, all went without a pass.
    public static func isStuck(passedByDay: [Bool], rules: PracticeRules = PracticeRules()) -> Bool
    {
        passedByDay.count >= rules.stuckDays && !passedByDay.suffix(rules.stuckDays).contains(true)
    }

    /// What an item's tempo says about it.
    public enum TempoVerdict: Equatable, Sendable {
        /// Its best clean tempo went up within `rules.stuckDays` days.
        case moving
        /// It hasn't for `rules.stuckDays` practice days or more.
        case notMoving
        /// No day has a tempo, so the pass rule decides instead.
        case unknown
    }

    /// An item's progress by its tempo (docs/design.md, *Today*: "a tempo
    /// has not improved for 5 practice days"). `bestByDay` is each practice
    /// day's best clean tempo, oldest first, nil on a day without one.
    public static func tempo(
        bestByDay: [Int?], rules: PracticeRules = PracticeRules()
    ) -> TempoVerdict {
        guard bestByDay.contains(where: { $0 != nil }) else { return .unknown }
        var best = Int.min
        var daysSince = 0
        for tempo in bestByDay {
            if let tempo, tempo > best {
                best = tempo
                daysSince = 0
            } else {
                daysSince += 1
            }
        }
        return daysSince >= rules.stuckDays ? .notMoving : .moving
    }

    /// A song's progress by tempo: the whole song's, each practice day's
    /// best clean run of it, oldest first, nil on a day without one; and
    /// each section's, played on its own, day for day. Either getting
    /// faster is the song moving, as working a section alone is how the
    /// method climbs back to the whole.
    public static func tempo(
        wholeSongByDay: [Int?], sectionsByDay: [[Int?]], rules: PracticeRules = PracticeRules()
    ) -> TempoVerdict {
        let verdicts = ([wholeSongByDay] + sectionsByDay).map { tempo(bestByDay: $0, rules: rules) }
        if verdicts.contains(.moving) { return .moving }
        return verdicts.contains(.notMoving) ? .notMoving : .unknown
    }

    /// One rep, as goals measure it.
    public struct Rep: Sendable {
        /// Whether it was clean.
        public let isClean: Bool
        /// Whether it was the step's first try, before warming up.
        public let isColdRun: Bool
        /// The tempo it was played at, if known.
        public let tempoBPM: Int?

        /// A rep, clean or not, cold or not, at `tempoBPM`.
        public init(isClean: Bool, isColdRun: Bool, tempoBPM: Int?) {
            self.isClean = isClean
            self.isColdRun = isColdRun
            self.tempoBPM = tempoBPM
        }
    }

    /// What a goal with a number measures.
    public enum Measure: Sendable {
        /// The fastest clean rep, in BPM.
        case tempo
        /// The most clean reps in a row, after the cold run.
        case streak
        /// Minutes practiced.
        case minutes
    }

    /// The reps of one step, on the item it worked on, in the order played.
    public struct ItemReps: Sendable {
        /// What the step worked on; nil for a step on no one item.
        public let item: PracticeItem?
        /// Its reps, in the order played.
        public let reps: [Rep]

        /// `reps` on `item`.
        public init(item: PracticeItem?, reps: [Rep]) {
            self.item = item
            self.reps = reps
        }
    }

    /// A day's practice, as its goals measure it (docs/design.md, *Today*:
    /// tempo, clean streak, time goals). A tempo or a streak counts only
    /// its item's reps.
    public struct DayTotals: Sendable {
        /// Minutes practiced.
        public let minutes: Int
        private let repsByItem: [PracticeItem: [Rep]]

        /// The totals of `steps`, in the order played, and `minutes`.
        public init(steps: [ItemReps], minutes: Int) {
            repsByItem = steps.reduce(into: [:]) { reps, step in
                if let item = step.item { reps[item, default: []] += step.reps }
            }
            self.minutes = minutes
        }

        /// The most clean reps in a row on `item` at `tempo` or faster, or
        /// at any tempo when nil; cold runs are left out.
        public func longestCleanRun(on item: PracticeItem, atLeast tempo: Int? = nil) -> Int {
            var run = 0
            var longest = 0
            for rep in repsByItem[item, default: []] where !rep.isColdRun {
                let fastEnough = tempo.map { (rep.tempoBPM ?? 0) >= $0 } ?? true
                run = rep.isClean && fastEnough ? run + 1 : 0
                longest = max(longest, run)
            }
            return longest
        }

        /// Whether the day reached `target` by `measure`: minutes of any
        /// practice; or, on `item`, `cleanToPass` clean in a row at the
        /// target tempo or faster, or the target's clean in a row. A tempo
        /// or a streak without an item can't be reached.
        public func isMet(
            _ measure: Measure, target: Int, on item: PracticeItem?, cleanToPass: Int
        ) -> Bool {
            switch (measure, item) {
            case (.minutes, _): minutes >= target
            case (.tempo, let item?): longestCleanRun(on: item, atLeast: target) >= cleanToPass
            case (.streak, let item?): longestCleanRun(on: item) >= target
            case (.tempo, nil), (.streak, nil): false
            }
        }
    }
}
