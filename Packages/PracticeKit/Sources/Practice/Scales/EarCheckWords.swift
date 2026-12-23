import Theory

extension ScaleStep {
    /// The note a mode's ear check listens for, as each scale has it:
    /// "F♯ in G major, F in G Mixolydian".
    public var earListenFor: String {
        guard let mode = scale.type.mode, let yardstick = earYardstick else { return "" }
        let changes = ModalScale(home: scale.key, mode: mode).changes
        let instead = changes.map(\.instead).joined(separator: " and ")
        let notes = changes.map(\.note).joined(separator: " and ")
        return "\(instead) in \(yardstick), \(notes) in \(scale.name)"
    }

    /// The ear check's line, as far as `check` has gone, nil before one
    /// starts, the step's ear part `isPassed` or not: a miss names the
    /// note to listen for, and after a second in a row, a day's rest; a
    /// miss once passed keeps the pass.
    public func earStatus(_ check: EarCheck?, isPassed: Bool) -> String {
        let rounds = check?.rounds.count ?? EarCheck.roundCount
        switch check?.state {
        case .asking(let round, let right):
            return "Round \(round + 1) of \(rounds): which did you hear? \(right) right so far."
        case .done(let right) where right >= EarCheck.needed:
            return "Ear: \(right) of \(rounds) right. Passed."
        case .done(let right) where isPassed:
            return "Ear: \(right) of \(rounds) right this time; it stays passed."
        case .done(let right):
            let next =
                (check?.missesInARow ?? 0) > 1
                ? "come back tomorrow, as an ear often hears it after a night's sleep"
                : "try again"
            return
                "Ear: \(right) of \(rounds) right; it needs \(EarCheck.needed). Listen for \(earListenFor): hear the two again, then \(next)."
        case nil where isPassed:
            return "Ear: passed. You told \(earYardstick ?? "") from \(scale.name)."
        case nil:
            return describe(.ear)
        }
    }

    /// What the button that starts a check says, after `check`: missed,
    /// it is tried again, as the line beside it says; passed, before or
    /// now, checked again.
    public func earStartTitle(after check: EarCheck?, isPassed: Bool) -> String {
        if isPassed { return "Check Again" }
        if case .done = check?.state { return "Try Again" }
        return "Start the Ear Check"
    }

    /// The major or minor a mode is told from, home as the mode spells it:
    /// "G major", "D♯ natural minor".
    var earYardstick: String? {
        guard let mode = scale.type.mode, let yardstick = mode.yardstick.scaleType else {
            return nil
        }
        let home = ModalScale(home: scale.key, mode: mode).notes[0]
        return "\(home) \(yardstick == .major ? "major" : "natural minor")"
    }
}
