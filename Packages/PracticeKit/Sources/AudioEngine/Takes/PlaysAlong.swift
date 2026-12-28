import Audio
import Foundation
import Library
import PracticeVocabulary
import Theory
import Tuner

/// How the song plays now, which a take must match to play along: its
/// speed, its Key, and Match Your Tuner's pull toward the A the person's
/// tuner tunes to, worked out from how far the recording was measured
/// from A = 440 Hz.
public struct SongPlaying: Equatable, Sendable {
    /// The speed; 1 is as recorded.
    public var speed: Double
    /// The Key the song plays in.
    public var keyShift: KeyShift
    /// Whether Match Your Tuner pulls the recording to the tuner's A.
    public var matchesTuner: Bool
    /// The A this Mac's tuner tunes to, as set in Settings › Advanced.
    public var tuner: PitchOfA
    /// How far the recording sits from A = 440 Hz, as measured; nil
    /// before it is, when it isn't moved.
    public var recordingOffset: Semitones?

    /// The song at `speed` in `keyShift`, pulled to `tuner`'s A while
    /// `matchesTuner`, its recording measured `recordingOffset` from A =
    /// 440 Hz.
    public init(
        speed: Double, keyShift: KeyShift, matchesTuner: Bool, tuner: PitchOfA,
        recordingOffset: Semitones?
    ) {
        self.speed = speed
        self.keyShift = keyShift
        self.matchesTuner = matchesTuner
        self.tuner = tuner
        self.recordingOffset = recordingOffset
    }

    /// The pitch the player plays it at: its Key, and, with Match Your
    /// Tuner on, the recording pulled to the tuner's A, unless a tuner
    /// calls it in tune with it already. A recording not yet measured
    /// isn't moved.
    public var pitch: PlayedPitch {
        guard matchesTuner, let recordingOffset else { return PlayedPitch(keyShift: keyShift) }
        let correction = RecordingPitch(offset: recordingOffset)
            .correction(toTunerAt: Semitones(tuner.semitonesFromStandard))
        return PlayedPitch(keyShift: keyShift, tuningCorrectionSemitones: correction.value)
    }
}

/// What the song must play at for a take that doesn't play along to: a
/// take is in real time, so it plays along only with the song played as
/// it was recorded.
public enum TakeNeeds: Equatable, Sendable {
    /// The take's own speed and Key.
    case speedAndKey(speed: Double, keyShift: KeyShift)
    /// Match Your Tuner off: the take was recorded with the recording
    /// unmoved.
    case matchYourTunerOff
    /// Match Your Tuner on, as it was recorded, with the tuner's A at
    /// `tuner` where it isn't now; nil where it is.
    case matchYourTunerOn(tuner: PitchOfA?)
    /// The tuner's A at the pitch it was recorded with.
    case tuner(PitchOfA)
    /// The recording measured as it was: it was imported again since,
    /// and measured too far apart for any tuner's A to make up.
    case tuningAsMeasured

    /// What a take's line says of it held out, silent, and what it plays
    /// along at, the Key named in the song's recorded key `key` where
    /// it's known: "Silent now: it plays along only at full speed and the
    /// original Key, as it was recorded."
    public func said(recordedIn key: ModalScale?) -> String {
        switch self {
        case .speedAndKey(let speed, let keyShift):
            let pace = Int((speed * 100).rounded())
            let paceSaid = pace == 100 ? "full speed" : "\(pace)%"
            let keySaid =
                keyShift == .none
                ? "the original Key" : "Key \(keyShift.saidAsMoved(recorded: key))"
            return "\(Self.silentNow) at \(paceSaid) and \(keySaid), as it was recorded."
        case .matchYourTunerOff:
            return "\(Self.silentNow) with Match Your Tuner off."
        case .matchYourTunerOn(nil):
            return "\(Self.silentNow) with Match Your Tuner on, as it was recorded."
        case .matchYourTunerOn(let tuner?):
            return "\(Self.silentNow) with Match Your Tuner on and \(Self.yourTuner(at: tuner)), "
                + "as it was recorded."
        case .tuner(let tuner):
            return "\(Self.silentNow) with \(Self.yourTuner(at: tuner)), as it was recorded."
        case .tuningAsMeasured:
            return "Doesn't play along: the song was imported again since, and its recording "
                + "is tuned apart from the one it was recorded with."
        }
    }

    /// How a held-out take's line begins: the state first, so a take
    /// checked to play along never reads as playing.
    private static let silentNow = "Silent now: it plays along only"

    /// "your tuner at A = 442 Hz (Settings › Advanced)", the pitch held
    /// together on a line, as ``Library/RecordingPitch/a440`` is.
    private static func yourTuner(at tuner: PitchOfA) -> String {
        "your tuner at A\u{00A0}=\u{00A0}\(tuner.shownHertz)\u{00A0}Hz (Settings › Advanced)"
    }
}

extension Take {
    /// Whether the take plays along with the song played as `song`: at
    /// the speed it was recorded at, and within what a tuner calls in
    /// tune of its pitch, the rule the player plays takes by.
    public func playsAlong(with song: SongPlaying) -> Bool {
        fits(speed: song.speed, transpose: Semitones(song.pitch.semitones))
    }

    /// What the song must play at for the take to play along with it,
    /// played as `song`; nil where it plays along.
    public func needs(toPlayAlongWith song: SongPlaying) -> TakeNeeds? {
        guard !playsAlong(with: song) else { return nil }
        guard isAt(speed: song.speed), song.keyShift == pitch.keyShift else {
            return .speedAndKey(speed: speed, keyShift: pitch.keyShift)
        }
        return tuningNeeded(by: song)
    }

    /// What Match Your Tuner and the tuner's A must be for the take to
    /// play along, its speed and Key the song's: a take recorded with
    /// the recording pulled to the tuner was pulled to the A the
    /// recording's measure and the take's pull give back, which Settings
    /// offered then. One outside what it offers was measured apart since.
    private func tuningNeeded(by song: SongPlaying) -> TakeNeeds {
        let pull = pitch.tuningCorrectionSemitones
        guard pull != 0 else { return .matchYourTunerOff }
        guard let offset = song.recordingOffset else { return .tuningAsMeasured }
        let semitones = pull + offset.value
        let tuner = PitchOfA(hertz: (PitchOfA.standard.hertz * pow(2, semitones / 12)).rounded())
        guard PitchOfA.offered.contains(tuner.hertz) else { return .tuningAsMeasured }
        let tunerMoved = tuner.shownHertz != song.tuner.shownHertz
        guard song.matchesTuner else { return .matchYourTunerOn(tuner: tunerMoved ? tuner : nil) }
        return tunerMoved ? .tuner(tuner) : .tuningAsMeasured
    }
}
