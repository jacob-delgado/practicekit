import Theory

/// Which string the tuner measures a sound from.
public enum StringChoice: Equatable, Sendable {
    /// The nearest of the tuning's strings, so strings plucked in turn
    /// need no clicks.
    case auto
    /// The string the person chose, however far off the sound is: a
    /// string tuned down three half steps is nearer the next string's note
    /// than its own.
    case string(GuitarString)
}

/// What the tuner tunes to: a tuning, and which of its strings it measures
/// from.
public struct TuningTarget: Equatable, Sendable {
    /// The tuning.
    public private(set) var tuning: GuitarTuning
    /// The string measured from.
    public private(set) var choice = StringChoice.auto

    /// `tuning`, finding the string played.
    public init(tuning: GuitarTuning = .standard) {
        self.tuning = tuning
    }

    /// Tunes to `tuning`, finding the string played again: a string chosen
    /// was one of the old tuning's.
    public mutating func choose(_ tuning: GuitarTuning) {
        self.tuning = tuning
        choice = .auto
    }

    /// Measures from `choice`: one of the tuning's strings, or whichever
    /// is nearest.
    public mutating func choose(_ choice: StringChoice) {
        self.choice = choice
    }

    /// What the tuner shows for `hertz` with A4 at `pitchOfA` hertz.
    public func reading(hertz: Double, pitchOfA: Double) -> TunerReading {
        TunerReading(hertz: hertz, pitchOfA: pitchOfA, tuning: tuning, choice: choice)
    }
}
