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
}
