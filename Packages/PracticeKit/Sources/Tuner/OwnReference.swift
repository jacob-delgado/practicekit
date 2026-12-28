/// The tuner's own reference string, as the input hears it. Through the
/// Mac's microphone with the sound out of speakers, a reading while it
/// rings may be the reference itself, in tune by definition: the tuner
/// would show the string in tune whatever the guitar's was, and the tuner
/// the app opens on would count the guitar tuned (``LaunchTuning``).
/// Then a reading is taken as none. Through headphones, or into an
/// interface's input, where the guitar is plugged in, the reference can't
/// reach the input, and none is heard: the tuner reads the guitar on,
/// beside it.
public struct OwnReference: Equatable, Sendable {
    /// Until when the input may hear it; nil while it can't.
    private let heardUntil: ContinuousClock.Instant?

    /// None heard: the reference silent, or where the input can't hear it.
    public init() {
        heardUntil = nil
    }

    /// The reference, heard by the input until it stops sounding at
    /// `end`, and a little after; nil, it didn't sound.
    public init(soundingUntil end: ContinuousClock.Instant?) {
        heardUntil = end.map { $0 + Self.echo }
    }

    /// The guitar in `reading`, heard at `now`: none while the reference
    /// may be what was heard.
    public func guitar(
        in reading: TunerReading?, at now: ContinuousClock.Instant
    ) -> TunerReading? {
        guard let heardUntil, now < heardUntil else { return reading }
        return nil
    }

    /// How long after the reference stops a reading may still hold it:
    /// the pitch detector's window, 4,096 samples (85 ms at 48 kHz), and
    /// the sound's way out of the speakers and back in.
    private static let echo: Duration = .milliseconds(250)
}
