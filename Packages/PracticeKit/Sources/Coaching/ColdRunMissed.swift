import Journal

/// A missed cold run that tried the song alone, once it held full speed:
/// the days it starts over, when any had counted since the last miss
/// (``ColdRunDays``), and how to play the reps, as the next cold run will
/// be played.
public struct ColdRunMissed: Equatable, Sendable {
    /// The song's full speed.
    public let fullSpeedBPM: Int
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
        guard case .atFullSpeed(_, let days) = stage, played.triesAlone,
            let fullSpeed = played.fullSpeedBPM
        else { return nil }
        fullSpeedBPM = fullSpeed
        self.needed = needed
        startedTheDaysOver = days > 0
    }

    /// "That starts the 2 days over: next time can be day 1. Play your
    /// reps at full speed (120 BPM) with the song's guitar still off, as
    /// the next cold run will be."; the first sentence only where days had
    /// counted.
    public var said: String {
        let reps =
            "Play your reps at full speed (\(fullSpeedBPM) BPM) with the song's guitar still off, "
            + "as the next cold run will be."
        guard startedTheDaysOver else { return reps }
        return "That \(Self.startsOver(needed: needed)): next time can be day 1. " + reps
    }

    /// What a miss does to the `needed` days, as both the coach and
    /// Progress say it: "starts the 2 days over".
    public static func startsOver(needed: Int) -> String { "starts the \(needed) days over" }
}
