/// The chord a mode builds on one of its degrees, and its numeral against
/// major: "♭VII" in Mixolydian, "♯iv°" in Lydian.
public struct ModeChord: Hashable, Sendable {
    /// "♭VII", or "iiiø7" for a seventh chord.
    public let numeral: String
    /// "F", "Bdim", "Fmaj7".
    public let name: String
    /// The chord.
    public let chord: Chord
    /// Its notes, root first, spelled as the mode spells them.
    public let tones: [String]

    /// The chord as VoiceOver hears its button: its degree, then its name,
    /// its quality the name's to say: "flat 7: F major".
    public var spoken: String {
        "\(Spelling.spoken(numeral: numeral)): \(Spelling.spoken(chord: chord, as: name))"
    }

    /// The chord tile's help tag, saying it plays, as a tile looks like a
    /// label, and where a name has no fret of its own, where it's played:
    /// "Hear F", "Hear C♭ (played as B)".
    public var help: String { "Hear \(Spelling.played(name))" }

    init(scale: ModalScale, degree: Int, sevenths: Bool) {
        let count = sevenths ? 4 : 3
        tones = (0..<count).map { scale.notes[(degree + 2 * $0) % 7] }
        let pitches = (0..<count).map { scale.pitches[(degree + 2 * $0) % 7] }
        let above = pitches.dropFirst().map { ($0.value - pitches[0].value + 12) % 12 }
        let quality = Self.quality(above)
        chord = Chord(root: pitches[0], quality: quality)
        name = tones[0] + quality.rawValue
        let roman = ["I", "II", "III", "IV", "V", "VI", "VII"][degree]
        let accidental = String(scale.degrees[degree].dropLast())
        let isMajor = above.first == 4
        let base = accidental + (isMajor ? roman : roman.lowercased())
        numeral =
            switch quality {
            case .diminished: base + "°"
            case .minor7Flat5: base + "ø7"
            case .major7: base + "maj7"
            case .dominant7, .minor7: base + "7"
            default: base
            }
    }

    /// The quality of a chord whose notes sit `above` semitones over its root.
    private static func quality(_ above: [Int]) -> ChordQuality {
        switch above {
        case [4, 7]: .major
        case [3, 7]: .minor
        case [3, 6]: .diminished
        case [4, 7, 11]: .major7
        case [4, 7, 10]: .dominant7
        case [3, 7, 10]: .minor7
        case [3, 6, 10]: .minor7Flat5
        default: .major
        }
    }
}
