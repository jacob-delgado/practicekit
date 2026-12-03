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

    /// The pitch class named `name` ("A", "C♯", "B♭", or with # and b).
    public init?(name: String) {
        let spelled = name.replacingOccurrences(of: "#", with: "♯").replacingOccurrences(
            of: "b", with: "♭", options: .anchored,
            range: name.index(after: name.startIndex)..<name.endIndex)
        guard
            let index = Self.sharpNames.firstIndex(of: spelled)
                ?? Self.flatNames.firstIndex(of: spelled)
        else { return nil }
        self.init(index)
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

    /// Semitones above the root, ascending within an octave.
    public var intervals: [Int] {
        switch self {
        case .major: [0, 2, 4, 5, 7, 9, 11]
        case .naturalMinor: [0, 2, 3, 5, 7, 8, 10]
        case .majorPentatonic: [0, 2, 4, 7, 9]
        case .minorPentatonic: [0, 3, 5, 7, 10]
        case .blues: [0, 3, 5, 6, 7, 10]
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
        }
    }

    /// Whether names in this scale read better with flats (minor keys and
    /// the blues are usually spelled that way on F, B♭ and E♭).
    var prefersFlats: Bool { self != .major && self != .majorPentatonic }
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

    /// "A minor pentatonic".
    public var name: String {
        let flats =
            [5, 10, 3, 8, 1].contains(key.value) && type.prefersFlats
            || [10, 3, 8, 1, 6].contains(key.value) && !type.prefersFlats
        return "\(key.name(flats: flats)) \(type.name)"
    }
}
