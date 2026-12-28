import Theory

/// The pitch the player plays a song at: its Key, and how far Match Your
/// Tuner pulls the recording toward the A the person's tuner tunes to. A
/// take keeps the one it was recorded at, as it keeps its speed: it is in
/// real time, so it plays along only with the song played the same.
public struct PlayedPitch: Equatable, Sendable {
    /// The Key the song plays in.
    public var keyShift: KeyShift
    /// The semitones Match Your Tuner moves the recording, on top of
    /// Key: 0 with it off, or before the recording's tuning is measured.
    public var tuningCorrectionSemitones: Double

    /// The song in `keyShift`, pulled `tuningCorrectionSemitones` toward
    /// the tuner's A.
    public init(keyShift: KeyShift, tuningCorrectionSemitones: Double = 0) {
        self.keyShift = keyShift
        self.tuningCorrectionSemitones = tuningCorrectionSemitones
    }

    /// The song as recorded: no Key, no correction.
    public static let asRecorded = PlayedPitch(keyShift: .none)

    /// The whole move, in semitones: Key and the correction together.
    public var semitones: Double { Double(keyShift.semitones) + tuningCorrectionSemitones }
}
