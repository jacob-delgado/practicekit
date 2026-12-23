/// The ear part of a mode's gate: ten rounds, each playing the mode or its
/// home's major or minor over a drone; the person says which, and the app
/// grades it. Nine right passes, which guessing meets about once in a
/// hundred checks.
public struct EarCheck: Hashable, Sendable {
    /// What a round plays.
    public enum Sound: Hashable, Sendable {
        /// The mode.
        case mode
        /// Its home's major or minor scale.
        case majorOrMinor
    }

    /// Where the check is.
    public enum State: Hashable, Sendable {
        /// Asking round `round` (from 0), with `right` answered right so far.
        case asking(round: Int, right: Int)
        /// Every round answered, `right` of them right.
        case done(right: Int)
    }

    /// A round answered: what it played, and whether the person heard it
    /// right.
    public struct Answered: Hashable, Sendable {
        /// What the round played.
        public let played: Sound
        /// Whether the answer was what it played.
        public let wasRight: Bool

        /// A round that played `played`, answered right or not.
        public init(played: Sound, wasRight: Bool) {
            self.played = played
            self.wasRight = wasRight
        }
    }

    /// Right answers needed to pass.
    public static let needed = 9
    /// How many rounds a check plays.
    public static let roundCount = 10

    /// Each round's sound, in order.
    public let rounds: [Sound]
    /// Where the check is.
    public private(set) var state: State
    /// The round answered last, so the person learns from each answer;
    /// nil before the first.
    public private(set) var lastAnswered: Answered?
    /// How many checks were missed in a row just before this one.
    public let missesBefore: Int

    /// A check playing `rounds` in order, after `missesBefore` checks
    /// missed in a row.
    public init(rounds: [Sound], missesBefore: Int = 0) {
        self.rounds = rounds
        self.missesBefore = missesBefore
        state = rounds.isEmpty ? .done(right: 0) : .asking(round: 0, right: 0)
    }

    /// Ten rounds, each drawn on its own, so the rounds played so far, and
    /// the count right that says them, tell nothing of the next: every way
    /// of guessing passes 11 checks in 1,024.
    public static func random<Generator: RandomNumberGenerator>(
        using generator: inout Generator
    ) -> EarCheck {
        EarCheck(
            rounds: (0..<roundCount).map { _ in
                Bool.random(using: &generator) ? .mode : .majorOrMinor
            })
    }

    /// What the round being asked plays; nil once done.
    public var playing: Sound? {
        guard case .asking(let round, _) = state else { return nil }
        return rounds[round]
    }

    /// How many checks in a row were missed, this one once it is.
    public var missesInARow: Int {
        guard case .done = state else { return missesBefore }
        return isPassed ? 0 : missesBefore + 1
    }

    /// A new check, drawn as ``random(using:)`` draws one, to try again
    /// after this one: a miss counts toward the misses in a row; a pass
    /// ends them.
    public func again<Generator: RandomNumberGenerator>(
        using generator: inout Generator
    ) -> EarCheck {
        let next = Self.random(using: &generator)
        return EarCheck(rounds: next.rounds, missesBefore: missesInARow)
    }

    /// Whether every round is answered and enough were right.
    public var isPassed: Bool {
        guard case .done(let right) = state else { return false }
        return right >= Self.needed
    }

    /// The check after the person answers the round asked with what they
    /// heard.
    public func answering(_ heard: Sound) -> EarCheck {
        guard case .asking(let round, var right) = state else { return self }
        let wasRight = rounds[round] == heard
        if wasRight { right += 1 }
        var next = self
        next.lastAnswered = Answered(played: rounds[round], wasRight: wasRight)
        let isLast = round + 1 == rounds.count
        next.state = isLast ? .done(right: right) : .asking(round: round + 1, right: right)
        return next
    }
}
