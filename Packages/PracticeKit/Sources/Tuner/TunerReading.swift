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

    /// Its number as an ordinal: "1st" for the top string, "6th" for the
    /// low one.
    public var ordinal: String {
        switch number {
        case 1: "1st"
        case 2: "2nd"
        case 3: "3rd"
        default: "\(number)th"
        }
    }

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

/// What the tuner shows for a detected pitch: the note heard, and the
/// string it is tuning, measured from that string's own pitch.
public struct TunerReading: Equatable, Sendable {
    /// The string a sound is tuning, or none.
    public enum Match: Equatable, Sendable {
        /// Tuning `string`, `cents` from its pitch; positive is sharp.
        case string(GuitarString, cents: Double)
        /// Near none of the strings: a fretted note, or a string far out of
        /// tune.
        case none
    }

    /// Within this many cents of a string counts as in tune: past it, a
    /// fretted chord audibly beats.
    public static let inTuneCents = 3.0
    /// How far a sound may be from a string and still be tuning it: two
    /// and a half half steps, halfway between strings a fourth apart, so a
    /// string a whole step off, as standard's low E is from Drop D, is
    /// still found.
    private static let farthestFromAString = 250.0

    /// The note nearest the sound, spelled as the tuning writes its notes.
    public let note: String
    /// That note's octave (A4 is 440 Hz).
    public let octave: Int
    /// The string being tuned, and how far off it is.
    public let match: Match
    /// The nearest note as a MIDI number.
    private let heardMIDI: Int

    /// The reading for `hertz` with A4 at `pitchOfA` hertz, on the string
    /// `choice` names, or the nearest of `tuning`'s, and spelled as the
    /// tuning is written.
    public init(
        hertz: Double, pitchOfA: Double = 440, tuning: GuitarTuning = .standard,
        choice: StringChoice = .auto
    ) {
        let sounding = 69 + 12 * log2(hertz / pitchOfA)
        heardMIDI = Int(sounding.rounded())
        note = PitchClass(heardMIDI).name(flats: tuning.isWrittenInFlats)
        octave = Int((Double(heardMIDI) / 12).rounded(.down)) - 1
        switch choice {
        case .auto: match = Self.nearest(sounding, among: tuning.strings)
        case .string(let string): match = .string(string, cents: Self.cents(sounding, from: string))
        }
    }

    /// The string nearest `sounding`, a MIDI number with a fraction for
    /// cents, if it is near enough to be the one being tuned.
    private static func nearest(_ sounding: Double, among strings: [GuitarString]) -> Match {
        let nearest = strings.min {
            abs(cents(sounding, from: $0)) < abs(cents(sounding, from: $1))
        }
        guard let nearest else { return .none }
        let cents = cents(sounding, from: nearest)
        return abs(cents) <= farthestFromAString ? .string(nearest, cents: cents) : .none
    }

    private static func cents(_ sounding: Double, from string: GuitarString) -> Double {
        (sounding - Double(string.midi)) * 100
    }

    /// The string being tuned, if any.
    public var string: GuitarString? {
        if case .string(let string, _) = match { string } else { nil }
    }

    /// How far from the string being tuned, in cents; positive is sharp.
    public var cents: Double? {
        if case .string(_, let cents) = match { cents } else { nil }
    }

    /// Whether the string is close enough to its pitch to call in tune.
    public var isInTune: Bool {
        cents.map { abs($0) < Self.inTuneCents } ?? false
    }

    /// What to do, in plain words; the needle shows how far. A sharp
    /// string is loosened below the note and brought up to it, as a string
    /// tuned up to pitch holds it. Past the needle's ends, nearer another
    /// note than the string's, the words name the note heard; the string's
    /// own note in another octave is another string played.
    public var advice: String {
        guard case .string(let string, let cents) = match else {
            return "Not close to any string: play one open string"
        }
        if isInTune { return "In tune" }
        if heardMIDI != string.midi, PitchClass(heardMIDI) == PitchClass(string.midi) {
            let way = heardMIDI > string.midi ? "higher" : "lower"
            return "This is a \(way) \(note): play the \(string.ordinal) string"
        }
        if heardMIDI > string.midi { return "This is \(note): loosen it down to \(string.note)" }
        if heardMIDI < string.midi { return "This is \(note): tighten it up to \(string.note)" }
        return cents > 0
            ? "Sharp: loosen it a little below \(string.note), then tighten up to it"
            : "Flat: tighten up to \(string.note)"
    }
}
