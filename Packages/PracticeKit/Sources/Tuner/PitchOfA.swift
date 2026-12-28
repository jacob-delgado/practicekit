import Foundation

/// The pitch of A above middle C (A4) the app tunes to (Settings ›
/// Advanced › Tune to): 440 Hz, the standard, unless the person changes
/// it to match an instrument tuned a little apart. The tuner, every note
/// the app plucks (Learn, the Quiz, the chord step, scales, the drone)
/// and songs with Match Your Tuner on follow it; exported mixes are tuned
/// to A = 440 Hz, for other players.
public struct PitchOfA: Equatable, Sendable {
    /// Its frequency in hertz.
    public let hertz: Double

    /// A4 at `hertz`.
    public init(hertz: Double) {
        self.hertz = hertz
    }

    /// The standard pitch, A4 at 440 Hz.
    public static let standard = PitchOfA(hertz: 440)

    /// The pitches of A Settings › Advanced offers, in hertz: 440, the
    /// standard, and a little either side of it, as bands and recordings
    /// tune.
    public static let offered = 430.0...450.0

    /// Its hertz as Settings and the tuner show it, whole: 440.
    public var shownHertz: Int { Int(hertz) }

    /// Whether it is the standard pitch, to the hertz shown.
    public var isStandard: Bool { shownHertz == Self.standard.shownHertz }

    /// How far it sits from the standard, in semitones: a song moved this
    /// far sounds in tune with a tuner at this pitch.
    public var semitonesFromStandard: Double { 12 * log2(hertz / Self.standard.hertz) }

    /// The pitch of the note `midi` (A4 is 69).
    public func hertz(ofMIDI midi: Int) -> Double {
        hertz * pow(2, Double(midi - 69) / 12)
    }

    /// The MIDI note, with its fraction, that `frequency` sounds.
    public func midi(ofHertz frequency: Double) -> Double {
        69 + 12 * log2(frequency / hertz)
    }
}
