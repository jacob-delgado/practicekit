import Foundation

/// A guitar string in standard tuning.
public struct GuitarString: Equatable, Sendable {
    /// The name shown (the high E is lowercase, as guitarists write it).
    public let name: String
    /// Its pitch at A = 440 Hz.
    public let hertz: Double

    /// Standard tuning, low to high.
    public static let standard = [
        GuitarString(name: "E", hertz: 82.41), GuitarString(name: "A", hertz: 110.00),
        GuitarString(name: "D", hertz: 146.83), GuitarString(name: "G", hertz: 196.00),
        GuitarString(name: "B", hertz: 246.94), GuitarString(name: "e", hertz: 329.63),
    ]
}

/// What the tuner shows for a detected pitch.
public struct TunerReading: Equatable, Sendable {
    private static let names = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]
    /// Within this many cents counts as in tune.
    public static let inTuneCents = 5.0

    /// The nearest note's name.
    public let note: String
    /// Its octave (A4 is 440 Hz).
    public let octave: Int
    /// How far from that note, -50 to 50 cents; positive is sharp.
    public let cents: Double
    /// The string being tuned: the one nearest in pitch.
    public let string: GuitarString

    /// The reading for `hertz` with A at `reference` Hz.
    public init(hertz: Double, reference: Double = 440) {
        let semitones = 12 * log2(hertz / reference)
        let nearest = semitones.rounded()
        let midi = Int(nearest) + 69
        note = Self.names[((midi % 12) + 12) % 12]
        octave = midi / 12 - 1
        cents = (semitones - nearest) * 100
        string =
            GuitarString.standard.min { abs(log2(hertz / $0.hertz)) < abs(log2(hertz / $1.hertz)) }
            ?? GuitarString.standard[0]
    }

    /// Whether the note is close enough to call in tune.
    public var isInTune: Bool { abs(cents) < Self.inTuneCents }

    /// What to do, in plain words.
    public var advice: String {
        if isInTune { return "In tune" }
        let amount = "\(Int(abs(cents).rounded())) cents"
        return cents > 0 ? "\(amount) sharp: tune down" : "\(amount) flat: tune up"
    }
}
