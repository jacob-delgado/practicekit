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

    /// A day's practice, as its goals measure it (docs/design.md, *Today*:
    /// tempo, clean streak, time goals).
    public struct DayTotals: Sendable {
        /// The fastest clean rep with a tempo, if any.
        public let bestCleanTempo: Int?
        /// The most clean reps in a row, cold runs left out.
        public let longestCleanRun: Int
        /// Minutes practiced.
        public let minutes: Int

        /// The totals of `reps`, in the order played, and `minutes`.
        public init(reps: [Rep], minutes: Int) {
            bestCleanTempo = reps.filter(\.isClean).compactMap(\.tempoBPM).max()
            var run = 0
            var longest = 0
            for rep in reps where !rep.isColdRun {
                run = rep.isClean ? run + 1 : 0
                longest = max(longest, run)
            }
            longestCleanRun = longest
            self.minutes = minutes
        }

        /// Whether the day reached `target` by `measure`.
        public func isMet(_ measure: Measure, target: Int) -> Bool {
            switch measure {
            case .tempo: (bestCleanTempo ?? 0) >= target
            case .streak: longestCleanRun >= target
            case .minutes: minutes >= target
            }
        }
    }
}
