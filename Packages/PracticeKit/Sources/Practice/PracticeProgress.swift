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
}
