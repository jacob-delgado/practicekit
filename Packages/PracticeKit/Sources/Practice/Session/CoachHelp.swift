/// Why the coach offered help.
public enum HelpReason: String, Sendable, CaseIterable {
    /// Misses in a row reached the method's number.
    case missesInARow
    /// The person said they're stuck.
    case stuck
    /// The person said they feel tense.
    case tense

    /// The help card's title, recorded each time it appears.
    public var title: String {
        switch self {
        case .missesInARow: "Three misses in a row"
        case .stuck: "Stuck"
        case .tense: "Feeling tense"
        }
    }
}

/// A piece of help: what it says, and what the player can do about it when
/// the person takes it.
public struct Suggestion: Hashable, Sendable {
    /// What the player does.
    public enum Action: Hashable, Sendable {
        /// Slow the song down this many beats per minute.
        case slowDown(bpm: Int)
        /// Loop two bars around the trouble.
        case smallerLoop
    }

    /// What it says.
    public let text: String
    /// What the player does, if anything.
    public let action: Action?

    /// A suggestion saying `text`, doing `action`.
    public init(_ text: String, action: Action? = nil) {
        self.text = text
        self.action = action
    }
}

/// The coach's help for the step: hidden, or offered for a reason with the
/// suggestions the person chose to try.
public enum CoachHelp: Equatable, Sendable {
    case hidden
    case offered(HelpReason, [Suggestion], taken: Set<Suggestion>)

    /// Why it is offered, or nil while hidden.
    public var reason: HelpReason? {
        if case .offered(let reason, _, _) = self { reason } else { nil }
    }

    /// What to suggest for `reason`. The player's actions (slow down, a
    /// smaller loop) only where the step plays a song for them to act on;
    /// slowing down by a share of its full speed, `fullSpeedBPM`, when it
    /// is known.
    public static func suggestions(
        for reason: HelpReason, playsSong: Bool, fullSpeedBPM: Int? = nil, rules: PracticeRules
    ) -> [Suggestion] {
        let slowDown = rules.tempoDown(forFullSpeed: fullSpeedBPM)
        let struggling = [
            playsSong
                ? Suggestion("Slow down \(slowDown) BPM.", action: .slowDown(bpm: slowDown))
                : Suggestion("Slow down until it's clean."),
            playsSong
                ? Suggestion(
                    "Make the loop smaller: two bars around the change.", action: .smallerLoop)
                : Suggestion("Practice just the hard part: a few notes around it."),
            Suggestion("Hear it first, then try again."),
        ]
        switch reason {
        case .missesInARow: return struggling
        case .stuck: return struggling + [Suggestion("Find what breaks before the next try.")]
        case .tense:
            return [
                "Use the least pressure that still rings.",
                "Drop your shoulders and shake your hands out.",
                "Slow down.", "Sharp pain, numbness or an aching wrist: stop for today.",
            ].map { Suggestion($0) }
        }
    }
}
