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

    /// Before the first string is plucked: nothing heard is the reference.
    public static let notPlucked = OwnReference(soundingUntil: nil, inputHearsTheOutput: false)

    /// The reference plucked, sounding until `end` (nil: it didn't
    /// sound), out of an output the input hears or not
    /// (`SoundPath.inputHearsTheOutput`): heard until it stops sounding,
    /// and a little after, where the input hears it; else never.
    public init(soundingUntil end: ContinuousClock.Instant?, inputHearsTheOutput: Bool) {
        heardUntil = inputHearsTheOutput ? end.map { $0 + Self.echo } : nil
    }

    /// Whether what the input hears at `now` may be the reference: the
    /// tuner says it listens again once the reference has ended.
    public func mayBeHeard(at now: ContinuousClock.Instant) -> Bool {
        guard let heardUntil else { return false }
        return now < heardUntil
    }

    /// The guitar in `reading`, heard at `now`: none while the reference
    /// may be what was heard.
    public func guitar(
        in reading: TunerReading?, at now: ContinuousClock.Instant
    ) -> TunerReading? {
        mayBeHeard(at: now) ? nil : reading
    }

    /// How long after the reference stops a reading may still hold it:
    /// the pitch detector's window, 4,096 samples (85 ms at 48 kHz), and
    /// the sound's way out of the speakers and back in.
    private static let echo: Duration = .milliseconds(250)
}
