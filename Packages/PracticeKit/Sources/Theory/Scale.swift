import Foundation

/// A note name without its octave: 0 is C, 1 is C sharp, up to 11, B.
public struct PitchClass: Hashable, Sendable, Comparable {
    /// 0 (C) to 11 (B).
    public let value: Int

    /// The pitch class `value` semitones above C, wrapped into one octave.
    public init(_ value: Int) {
        self.value = ((value % 12) + 12) % 12
    }

    private static let sharpNames = [
        "C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B",
    ]
    private static let flatNames = [
        "C", "D♭", "D", "E♭", "E", "F", "G♭", "G", "A♭", "A", "B♭", "B",
    ]

    /// The name, spelled with flats when `flats` is true.
    public func name(flats: Bool = false) -> String {
        (flats ? Self.flatNames : Self.sharpNames)[value]
    }

    /// The pitch class named `name`: a letter and any sharps or flats ("A",
    /// "C♯", "B♭", "E♯", "C♭", "F𝄪", or with # and b).
    public init?(name: String) {
        let naturals: [Character: Int] = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11]
        guard let letter = name.first, let natural = naturals[letter] else { return nil }
        var offset = 0
        for accidental in name.dropFirst() {
            switch accidental {
            case "♯", "#": offset += 1
            case "♭", "b": offset -= 1
            case "𝄪": offset += 2
            case "𝄫": offset -= 2
            default: return nil
            }
        }
        self.init(natural + offset)
    }

    /// Ordered from C up to B.
    public static func < (lhs: PitchClass, rhs: PitchClass) -> Bool { lhs.value < rhs.value }
}

/// The kinds of scale the scale step teaches.
public enum ScaleType: String, CaseIterable, Sendable, Codable {
    case major
    case naturalMinor
    case majorPentatonic
    case minorPentatonic
    case blues
    case lydian
    case mixolydian
    case dorian
    case phrygian

    /// Whether it is played in the pentatonic's five boxes: the
    /// pentatonics, and the blues scale, a minor pentatonic with one note
    /// added.
    public var isPentatonicShape: Bool {
        switch self {
        case .majorPentatonic, .minorPentatonic, .blues: true
        case .major, .naturalMinor, .lydian, .mixolydian, .dorian, .phrygian: false
        }
    }

    /// Semitones above the root, ascending within an octave.
    public var intervals: [Int] {
        switch self {
        case .major: [0, 2, 4, 5, 7, 9, 11]
        case .naturalMinor: [0, 2, 3, 5, 7, 8, 10]
        case .majorPentatonic: [0, 2, 4, 7, 9]
        case .minorPentatonic: [0, 3, 5, 7, 10]
        case .blues: [0, 3, 5, 6, 7, 10]
        case .lydian, .mixolydian, .dorian, .phrygian: mode?.intervals ?? []
        }
    }

    /// The name as a person would say it.
    public var name: String {
        switch self {
        case .major: "major"
        case .naturalMinor: "natural minor"
        case .majorPentatonic: "major pentatonic"
        case .minorPentatonic: "minor pentatonic"
        case .blues: "blues"
        case .lydian, .mixolydian, .dorian, .phrygian: mode?.name ?? rawValue
        }
    }

    /// The mode it drills, for the four modes beyond major and minor.
    public var mode: Mode? {
        switch self {
        case .lydian: .lydian
        case .mixolydian: .mixolydian
        case .dorian: .dorian
        case .phrygian: .phrygian
        default: nil
        }
    }

    /// Whether the scale is built on a minor third: minor keys spell their
    /// tonics differently from major ones.
    var isMinor: Bool { mode.map { !$0.isMajor } ?? (self != .major && self != .majorPentatonic) }

    /// The black-key roots spelled with a flat, as the keys are usually
    /// written: D♭, E♭, A♭ and B♭ major (F♯, not G♭); but E♭ and B♭ minor
    /// beside C♯, F♯ and G♯ minor, the keys with fewer accidentals.
    var flatRoots: Set<Int> { isMinor ? [3, 10] : [1, 3, 8, 10] }
}

/// A scale: a key and a type.
public struct Scale: Hashable, Sendable {
    /// The root.
    public let key: PitchClass
    /// Major, minor, pentatonic or blues.
    public let type: ScaleType

    /// The scale of `type` on `key`.
    public init(key: PitchClass, type: ScaleType) {
        self.key = key
        self.type = type
    }

    /// Its notes, root first.
    public var pitchClasses: [PitchClass] {
        type.intervals.map { PitchClass(key.value + $0) }
    }

    /// Whether `pitch` is one of its notes.
    public func contains(_ pitch: PitchClass) -> Bool {
        type.intervals.contains(PitchClass(pitch.value - key.value).value)
    }

    /// "A minor pentatonic", or a mode spelled as it is written: "G♭ Lydian".
    public var name: String {
        if let mode = type.mode { return ModalScale(home: key, mode: mode).name }
        return "\(key.name(flats: type.flatRoots.contains(key.value))) \(type.name)"
    }
}
