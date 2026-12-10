import Foundation

/// A chord's quality, written as its symbol's suffix.
public enum ChordQuality: String, CaseIterable, Sendable, Codable {
    case major = ""
    case minor = "m"
    case dominant7 = "7"
    case minor7 = "m7"
    case major7 = "maj7"
    case sus2
    case sus4
    case power = "5"
    case diminished = "dim"
    /// Half-diminished: the seventh chord on a major key's seventh degree.
    case minor7Flat5 = "m7♭5"
    case sixth = "6"
    case add9

    /// The quality said aloud: "minor", "seven", "minor seven flat five".
    public var spokenName: String {
        switch self {
        case .major: "major"
        case .minor: "minor"
        case .dominant7: "seven"
        case .minor7: "minor seven"
        case .major7: "major seven"
        case .sus2: "sus two"
        case .sus4: "sus four"
        case .power: "five"
        case .diminished: "diminished"
        case .minor7Flat5: "minor seven flat five"
        case .sixth: "six"
        case .add9: "add nine"
        }
    }
}

/// A chord by name: a root and a quality, like "F♯m7".
public struct Chord: Hashable, Sendable, Codable {
    /// The root.
    public let root: PitchClass
    /// Major, minor, seventh and so on.
    public let quality: ChordQuality

    /// `root` with `quality`.
    public init(root: PitchClass, quality: ChordQuality) {
        self.root = root
        self.quality = quality
    }

    /// The chord a symbol names: a letter, an optional ♯ or ♭ (or # and b),
    /// and a quality ("", "m", "7", "m7", "maj7", "sus2", "sus4", "5", "dim",
    /// "m7♭5" or "m7b5", "6", "add9").
    public init?(symbol: String) {
        let text = symbol.trimmingCharacters(in: .whitespaces)
        guard let letter = text.first, letter.isLetter else { return nil }
        var rest = text.dropFirst()
        var name = String(letter).uppercased()
        if let accidental = rest.first, "#♯b♭".contains(accidental) {
            name.append(accidental)
            rest = rest.dropFirst()
        }
        let suffix = String(rest).replacingOccurrences(of: "b5", with: "♭5")
        guard let root = PitchClass(name: name), let quality = ChordQuality(rawValue: suffix)
        else { return nil }
        self.init(root: root, quality: quality)
    }

    /// The chord `symbol` likely means when it isn't one: H, the German
    /// name for B, read as B ("H7" is B7). Nil for a chord or for nonsense.
    public static func suggestion(for symbol: String) -> Chord? {
        let text = symbol.trimmingCharacters(in: .whitespaces)
        guard Chord(symbol: text) == nil, text.first?.uppercased() == "H" else { return nil }
        return Chord(symbol: "B" + text.dropFirst())
    }

    /// "F♯m7": the root as chord charts usually write it, then the quality.
    public var symbol: String { rootName + quality.rawValue }

    /// The root as chord charts usually write it. Major chords take D♭,
    /// E♭, A♭ and B♭ but F♯; minor chords take C♯, F♯ and G♯ (the iii and
    /// vi of A, D and E) but E♭ and B♭; diminished and half-diminished
    /// chords, nearly always a sharp key's vii, take sharps.
    public var rootName: String {
        let flats: Set<Int> =
            switch quality {
            case .minor, .minor7: [3, 10]
            case .diminished, .minor7Flat5: []
            default: [1, 3, 8, 10]
            }
        return root.name(flats: flats.contains(root.value))
    }

    /// The same chord moved by `shift`: Am7 up 2 is Bm7.
    public func transposed(by shift: KeyShift) -> Chord {
        Chord(root: PitchClass(root.value + shift.semitones), quality: quality)
    }

    /// Semitones above the root, lowest first.
    public var intervalsFromRoot: [Int] { intervals.sorted() }

    /// Its notes, root first.
    public var pitches: [PitchClass] { intervalsFromRoot.map { PitchClass(root.value + $0) } }

    /// Semitones above the root.
    var intervals: Set<Int> {
        switch quality {
        case .major: [0, 4, 7]
        case .minor: [0, 3, 7]
        case .dominant7: [0, 4, 7, 10]
        case .minor7: [0, 3, 7, 10]
        case .major7: [0, 4, 7, 11]
        case .sus2: [0, 2, 7]
        case .sus4: [0, 5, 7]
        case .power: [0, 7]
        case .diminished: [0, 3, 6]
        case .minor7Flat5: [0, 3, 6, 10]
        case .sixth: [0, 4, 7, 9]
        // The ninth is an octave above the second; as a pitch class, 2.
        case .add9: [0, 2, 4, 7]
        }
    }

    /// Reads a chord written as its symbol.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let symbol = try container.decode(String.self)
        guard let chord = Chord(symbol: symbol) else {
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "\(symbol) is not a chord PracticeKit knows")
        }
        self = chord
    }

    /// Writes the chord as its symbol, so a file reads like a chord chart.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(symbol)
    }

    /// Whether `pitch` belongs to the chord.
    public func contains(_ pitch: PitchClass) -> Bool {
        intervals.contains(PitchClass(pitch.value - root.value).value)
    }
}
