import Foundation
import Theory

/// A guitar string to tune: which one it is, and the note it is tuned to.
public struct GuitarString: Equatable, Sendable {
    /// Its number as guitarists count: 1 for the top (high) string, up to
    /// 6 for the low one.
    public let number: Int
    /// Its note as a MIDI number (A above middle C, A4, is 69).
    public let midi: Int
    /// Its note's name, spelled as the tuning writes it: "E♭" in E♭
    /// standard.
    public let note: String
    /// Its name on a button, as tab writes it: "e" for a top E above a low
    /// "E".
    public let name: String

    /// Its pitch with A4 at `pitchOfA` hertz.
    public func hertz(pitchOfA: Double) -> Double {
        pitchOfA * pow(2, Double(midi - 69) / 12)
    }
}

extension GuitarTuning {
    /// The strings to tune, low first.
    public var strings: [GuitarString] {
        let notes = stringNames
        let names = tabNames
        return midi.indices.map { index in
            GuitarString(
                number: midi.count - index, midi: midi[index], note: notes[index],
                name: names[index])
        }
    }
}

/// What the tuner shows for a detected pitch.
public struct TunerReading: Equatable, Sendable {
    /// Within this many cents counts as in tune.
    public static let inTuneCents = 3.0

    /// The nearest note's name, spelled as the tuning writes its notes.
    public let note: String
    /// Its octave (A4 is 440 Hz).
    public let octave: Int
    /// How far from that note, -50 to 50 cents; positive is sharp.
    public let cents: Double
    /// The string being tuned: the one nearest in pitch.
    public let string: GuitarString?

    /// The reading for `hertz` with A4 at `pitchOfA` hertz, nearest of
    /// `tuning`'s strings and spelled as it is written.
    public init(hertz: Double, pitchOfA: Double = 440, tuning: GuitarTuning = .standard) {
        let semitones = 12 * log2(hertz / pitchOfA)
        let nearest = semitones.rounded()
        let midi = Int(nearest) + 69
        note = PitchClass(midi).name(flats: tuning.isWrittenInFlats)
        octave = midi / 12 - 1
        cents = (semitones - nearest) * 100
        string = tuning.strings.min {
            abs(log2(hertz / $0.hertz(pitchOfA: 440))) < abs(log2(hertz / $1.hertz(pitchOfA: 440)))
        }
    }

    /// Whether the note is close enough to call in tune.
    public var isInTune: Bool { abs(cents) < Self.inTuneCents }

    /// What to do, in plain words; the needle shows how far. A sharp
    /// string is loosened below the note and brought up to it, as a string
    /// tuned up to pitch holds it.
    public var advice: String {
        if isInTune { return "In tune" }
        return cents > 0
            ? "Sharp: loosen below the note, then tune up to it" : "Flat: tune up to the note"
    }
}
