/// One try at an item.
public enum Rep: Equatable, Sendable {
    /// Played cleanly.
    case clean
    /// Not clean.
    case miss
}

/// The coach for an item: a cold run first, then clean reps in a row until
/// it passes. A miss starts the count again; misses in a row bring help.
public struct RepCoach: Equatable, Sendable {
    /// How the first, unwarmed try went, once it has been played.
    public private(set) var coldRun: Rep?
    /// Clean reps in a row now.
    public private(set) var streak = 0
    /// The longest clean streak so far.
    public private(set) var bestStreak = 0
    /// Misses in a row now.
    public private(set) var missesInARow = 0
    /// Every rep after the cold run, in order.
    public private(set) var reps: [Rep] = []
    private let rules: PracticeRules
    private let startsCold: Bool

    /// A coach following `rules`; song items start with a cold run.
    public init(rules: PracticeRules = PracticeRules(), startsWithColdRun: Bool) {
        self.rules = rules
        startsCold = startsWithColdRun
    }

    /// Whether the next rep is the cold run.
    public var awaitsColdRun: Bool { startsCold && coldRun == nil }
    /// Whether the item has passed: enough clean reps in a row.
    public var hasPassed: Bool { bestStreak >= rules.cleanToPass }
    /// Whether the coach should offer help.
    public var needsHelp: Bool { missesInARow >= rules.missesBeforeHelp }
    /// Clean reps needed in a row, for the dots.
    public var target: Int { rules.cleanToPass }

    /// Records one try.
    public mutating func record(_ rep: Rep) {
        if awaitsColdRun {
            coldRun = rep
            return
        }
        reps.append(rep)
        switch rep {
        case .clean:
            streak += 1
            missesInARow = 0
            bestStreak = max(bestStreak, streak)
        case .miss:
            streak = 0
            missesInARow += 1
        }
    }

    /// Clears the misses once help has been taken, so it is not offered again
    /// straight away.
    public mutating func tookHelp() {
        missesInARow = 0
    }
}
