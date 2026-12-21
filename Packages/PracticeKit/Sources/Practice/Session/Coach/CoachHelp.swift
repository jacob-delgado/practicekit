import PracticeVocabulary

/// A piece of help: what it says, and what the player can do about it when
/// the person takes it.
public struct Suggestion: Hashable, Sendable {
    /// What the player does.
    public enum Action: Hashable, Sendable {
        /// Slow the song down this far.
        case slowDown(SlowDown)
        /// Loop two bars around the trouble.
        case smallerLoop
    }

    /// Which of the coach's suggestions it is.
    public let kind: CoachSuggestion
    /// What the player does, if anything.
    public let action: Action?

    /// The suggestion `kind`, doing `action`.
    public init(_ kind: CoachSuggestion, action: Action? = nil) {
        self.kind = kind
        self.action = action
    }

    /// What it says: "Slow down 8 BPM.", or "Slow down 10%." on a song
    /// whose tempo isn't known.
    public var text: String { kind.words(slowingDownBy: slowDown) }

    /// How far it slows the song down, when that is what it does.
    public var slowDown: SlowDown? {
        if case .slowDown(let amount) = action { amount } else { nil }
    }

    /// How far it slows the song down as a share of its full speed,
    /// `fullSpeedBPM`, as the journal keeps it; nil when it doesn't slow
    /// down, or slows by BPM and the full speed isn't known.
    public func slowDownShare(ofFullSpeed fullSpeedBPM: Int?) -> Double? {
        switch slowDown {
        case .bpm(let bpm):
            guard let fullSpeedBPM, fullSpeedBPM > 0 else { return nil }
            return Double(bpm) / Double(fullSpeedBPM)
        case .shareOfFullSpeed(let share): return share
        case nil: return nil
        }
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
    /// slowing down by a share of its full speed, in BPM at `fullSpeedBPM`
    /// when it is known, else as the share itself.
    public static func suggestions(
        for reason: HelpReason, playsSong: Bool, fullSpeedBPM: Int? = nil, rules: PracticeRules
    ) -> [Suggestion] {
        let slowDown =
            fullSpeedBPM.map { SlowDown.bpm(rules.tempoDown(forFullSpeed: $0)) }
            ?? .shareOfFullSpeed(rules.tempoDownShare)
        let struggling = [
            playsSong
                ? Suggestion(.slowDownBy, action: .slowDown(slowDown))
                : Suggestion(.slowDownUntilClean),
            playsSong
                ? Suggestion(.smallerLoop, action: .smallerLoop) : Suggestion(.justTheHardPart),
            Suggestion(.hearItFirst),
        ]
        switch reason {
        case .missesInARow: return struggling
        case .stuck: return struggling + [Suggestion(.findWhatBreaks)]
        case .tense:
            return [.leastPressure, .dropYourShoulders, .slowDown, .stopForPain].map {
                Suggestion($0)
            }
        }
    }
}
