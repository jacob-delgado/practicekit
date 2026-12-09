import Foundation

/// A guitar string and the note it is tuned to.
public struct GuitarString: Equatable, Sendable {
    /// The name shown (the high E is lowercase, as guitarists write it).
    public let name: String
    /// Its pitch at A = 440 Hz.
    public let hertz: Double

    /// A string tuned to `hertz`, shown as `name`.
    public init(name: String, hertz: Double) {
        self.name = name
        self.hertz = hertz
    }

    /// The strings of a tuning given as MIDI notes and names, low first;
    /// the top string's name is lowercase, as guitarists write it.
    public static func tuning(midi: [Int], names: [String]) -> [GuitarString] {
        zip(midi, names).enumerated().map { index, string in
            let name = index == midi.count - 1 ? string.1.lowercased() : string.1
            return GuitarString(name: name, hertz: 440 * pow(2, Double(string.0 - 69) / 12))
        }
    }

    /// Standard tuning, low to high.
    public static let standard = [
        GuitarString(name: "E", hertz: 82.41), GuitarString(name: "A", hertz: 110.00),
        GuitarString(name: "D", hertz: 146.83), GuitarString(name: "G", hertz: 196.00),
        GuitarString(name: "B", hertz: 246.94), GuitarString(name: "e", hertz: 329.63),
    ]
}

/// What the tuner shows for a detected pitch.
public struct TunerReading: Equatable, Sendable {
    private static let sharps = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]
    private static let flats = ["C", "D♭", "D", "E♭", "E", "F", "G♭", "G", "A♭", "A", "B♭", "B"]
    /// Within this many cents counts as in tune.
    public static let inTuneCents = 3.0

    /// The nearest note's name, spelled as the strings are: in flats for
    /// a tuning whose strings are named in flats (E♭ standard), otherwise
    /// in sharps.
    public let note: String
    /// Its octave (A4 is 440 Hz).
    public let octave: Int
    /// How far from that note, -50 to 50 cents; positive is sharp.
    public let cents: Double
    /// The string being tuned: the one nearest in pitch.
    public let string: GuitarString

    /// The reading for `hertz` with A at `reference` Hz, nearest of `strings`
    /// and spelled as they are.
    public init(
        hertz: Double, reference: Double = 440, strings: [GuitarString] = GuitarString.standard
    ) {
        let semitones = 12 * log2(hertz / reference)
        let nearest = semitones.rounded()
        let midi = Int(nearest) + 69
        let names = strings.contains { $0.name.contains("♭") } ? Self.flats : Self.sharps
        note = names[((midi % 12) + 12) % 12]
        octave = midi / 12 - 1
        cents = (semitones - nearest) * 100
        string =
            strings.min { abs(log2(hertz / $0.hertz)) < abs(log2(hertz / $1.hertz)) }
            ?? GuitarString.standard[0]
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
