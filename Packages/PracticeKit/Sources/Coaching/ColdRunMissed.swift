import Journal

/// A missed cold run that tried the song alone, once it held full speed:
/// the days it starts over, when any had counted since the last miss
/// (``ColdRunDays``), and how to play the reps.
public struct ColdRunMissed: Equatable, Sendable {
    /// How many days of a clean one the song needs.
    public let needed: Int
    /// Whether days had counted since the last miss, which this one
    /// starts over.
    public let startedTheDaysOver: Bool

    /// What a missed cold run of the whole song, played as `played`, did
    /// for a song at `stage`, of the `needed` days it takes; nil for one
    /// that didn't try alone (``HowPlayed/triesAlone``), and before the
    /// song held full speed or once it is ready.
    public init?(missedColdRun played: HowPlayed, at stage: FullSpeedStage?, needed: Int) {
        guard case .atFullSpeed(_, let days) = stage, played.triesAlone else { return nil }
        self.needed = needed
        startedTheDaysOver = days > 0
    }

    /// "That starts the 2 days over: next time can be day 1. Play your
    /// reps at full speed with the song's guitar still off."; the first
    /// sentence only where days had counted. Only what holds once the
    /// step's set-up drops after the cold run: Key and the person's mix
    /// come back, so not "as the next cold run will be"; and the tempo
    /// not again, as the run's line just said it.
    public var said: String {
        let reps = "Play your reps at full speed with the song's guitar still off."
        return daysSaid.map { "\($0) \(reps)" } ?? reps
    }

    /// "That starts the 2 days over: next time can be day 1.", where days
    /// had counted; nil otherwise. What the miss did, said alone where
    /// the step asks for no reps, as while its song can't play.
    public var daysSaid: String? {
        guard startedTheDaysOver else { return nil }
        return "That \(Self.startsOver(needed: needed)): next time can be day 1."
    }

    /// What a miss does to the `needed` days, as both the coach and
    /// Progress say it: "starts the 2 days over".
    public static func startsOver(needed: Int) -> String { "starts the \(needed) days over" }
}
