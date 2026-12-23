import Audio
import Theory

/// How far a recording sits from A = 440 Hz, and the move that puts it in
/// tune with a pitch of A. Two pitches, on purpose: the player pulls a
/// recording to the A the person's own tuner tunes to
/// (``correction(toTunerAt:)``), while export retunes its mixes to A =
/// 440 Hz (``correctionToA440``), the pitch other players tune to. Both
/// count in tune as a tuner counts a string (``Theory/InTune/cents``), so
/// a recording called in tune with a pitch is never moved toward it.
public struct RecordingPitch: Equatable, Sendable {
    /// "A = 440 Hz", held together on a line, as one broken inside it
    /// reads as two things.
    public static let a440 = "A\u{00A0}=\u{00A0}440\u{00A0}Hz"

    /// How far it sits from A = 440 Hz; positive is sharp.
    public let offset: Semitones

    /// A recording `offset` from A = 440 Hz.
    public init(offset: Semitones) {
        self.offset = offset
    }

    /// The move the player makes, putting it in tune with the person's
    /// tuner, set `tuner` from A = 440 Hz in Settings › Advanced; none
    /// when it is in tune with it already.
    public func correction(toTunerAt tuner: Semitones) -> Semitones {
        correction(toward: tuner)
    }

    /// The move export makes, putting it in tune with A = 440 Hz for the
    /// other players its mixes go to, whatever this Mac's tuner is set
    /// to; none when it is in tune with it already.
    public var correctionToA440: Semitones { correction(toward: Semitones(0)) }

    /// Whether it is in tune with A = 440 Hz, as a tuner counts a string.
    public var isInTune: Bool { correctionToA440 == Semitones(0) }

    /// The move that puts it in tune with the A `target` from 440 Hz;
    /// none within what a tuner calls in tune.
    private func correction(toward target: Semitones) -> Semitones {
        let move = target.value - offset.value
        return abs(move * 100) < InTune.cents ? Semitones(0) : Semitones(move)
    }

    /// How far it is from A = 440 Hz, as a tuner says it: "18 cents flat",
    /// or "in tune".
    public var off: String {
        guard !isInTune else { return "in tune" }
        let cents = Int((offset.value * 100).rounded())
        return "\(abs(cents)) cents \(cents > 0 ? "sharp" : "flat")"
    }

    /// How it sits from the person's tuner, set `tuner` from A = 440 Hz,
    /// in plain words: "in tune with your tuner"; or "a little flat"
    /// (under ``aLittle`` cents), "flat" from there.
    public func howItSits(fromTunerAt tuner: Semitones) -> String {
        let move = correction(toTunerAt: tuner)
        guard move != Semitones(0) else { return "in tune with your tuner" }
        let cents = abs(move.value * 100)
        return (cents < Self.aLittle ? "a little " : "") + (move.value < 0 ? "sharp" : "flat")
    }

    /// How it sits from the person's tuner (``howItSits(fromTunerAt:)``),
    /// and what the player does about it: "; Match Your Tuner tunes it to
    /// your tuner as it plays" while that is on (`matchesTuner`), as the
    /// player then moves it (``correction(toTunerAt:)``), or "; turn on
    /// Match Your Tuner to tune it to your tuner" while it's off; nothing
    /// more in tune.
    public func saidPlainly(tunerAt tuner: Semitones, matchesTuner: Bool) -> String {
        let how = howItSits(fromTunerAt: tuner)
        guard correction(toTunerAt: tuner) != Semitones(0) else { return how }
        return how
            + (matchesTuner
                ? "; Match Your Tuner tunes it to your tuner as it plays"
                : "; turn on Match Your Tuner to tune it to your tuner")
    }

    /// The cents a recording is off "a little" within: past it, a
    /// musician hears it plainly off.
    public static let aLittle = 20.0

    /// "18 cents flat of A = 440 Hz", or "in tune with A = 440 Hz".
    public var said: String {
        isInTune ? "in tune with \(Self.a440)" : "\(off) of \(Self.a440)"
    }

    /// How far it is from A = 440 Hz (``said``), then, with the person's
    /// tuner set `tuner` from it, at `hertz`, how far from that: "in tune
    /// with A = 440 Hz: 8 cents flat of your tuner's A = 442 Hz", so the
    /// words that go from the tuner agree with the figures.
    public func said(tunerAt tuner: Semitones, hertz: Int) -> String {
        guard tuner != Semitones(0) else { return said }
        let tunersA = "your tuner's A\u{00A0}=\u{00A0}\(hertz)\u{00A0}Hz"
        let fromTuner = RecordingPitch(offset: Semitones(offset.value - tuner.value))
        let how = fromTuner.isInTune ? "in tune with \(tunersA)" : "\(fromTuner.off) of \(tunersA)"
        return "\(said): \(how)"
    }
}
