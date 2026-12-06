/// The ear part of a mode's gate: five rounds, each playing the mode or its
/// home's major or minor over a drone; the person says which, and the app
/// grades it. Four right passes.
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

    /// Right answers needed to pass.
    public static let needed = 4

    /// Each round's sound, in order.
    public let rounds: [Sound]
    /// Where the check is.
    public private(set) var state: State

    /// A check playing `rounds` in order.
    public init(rounds: [Sound]) {
        self.rounds = rounds
        state = rounds.isEmpty ? .done(right: 0) : .asking(round: 0, right: 0)
    }

    /// Five rounds in a random order, each sound at least twice, so neither
    /// guessing one answer nor alternating passes.
    public static func random<Generator: RandomNumberGenerator>(
        using generator: inout Generator
    )
        -> EarCheck
    {
        let fifth: Sound = Bool.random(using: &generator) ? .mode : .majorOrMinor
        let rounds: [Sound] = [.mode, .mode, .majorOrMinor, .majorOrMinor, fifth]
        return EarCheck(rounds: rounds.shuffled(using: &generator))
    }

    /// What the round being asked plays; nil once done.
    public var playing: Sound? {
        guard case .asking(let round, _) = state else { return nil }
        return rounds[round]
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
        if rounds[round] == heard { right += 1 }
        var next = self
        let isLast = round + 1 == rounds.count
        next.state = isLast ? .done(right: right) : .asking(round: round + 1, right: right)
        return next
    }
}
