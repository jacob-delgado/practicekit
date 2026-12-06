/// The seven modes, brightest to darkest. Each is the major scale's notes
/// with a different note as home; on one home, each step darker lowers one
/// note a half step.
public enum Mode: String, CaseIterable, Sendable, Codable {
    case lydian
    case ionian
    case mixolydian
    case dorian
    case aeolian
    case phrygian
    case locrian

    /// Its place from brightest (0, Lydian) to darkest (6, Locrian).
    public var brightness: Int { Self.allCases.firstIndex(of: self) ?? 0 }

    /// "Mixolydian".
    public var name: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    /// What most people call the two everyday modes: major and minor.
    public var plainName: String? {
        switch self {
        case .ionian: "major"
        case .aeolian: "minor"
        default: nil
        }
    }

    /// Which note of its major scale is home: Dorian is the major scale
    /// from its 2nd note, Mixolydian from its 5th (0 is the 1st).
    var degreeInParent: Int {
        switch self {
        case .ionian: 0
        case .dorian: 1
        case .phrygian: 2
        case .lydian: 3
        case .mixolydian: 4
        case .aeolian: 5
        case .locrian: 6
        }
    }

    /// Whether the mode has a major third, so is heard against major; the
    /// others are heard against minor.
    public var isMajor: Bool { [.lydian, .ionian, .mixolydian].contains(self) }

    /// Major or minor itself: the yardsticks the other modes differ from.
    public var isYardstick: Bool { self == .ionian || self == .aeolian }

    /// The yardstick it is heard against.
    public var yardstick: Mode { isMajor ? .ionian : .aeolian }

    /// Semitones above home, ascending.
    public var intervals: [Int] {
        let major = ScaleType.major.intervals
        return (0..<7).map { (major[(degreeInParent + $0) % 7] - major[degreeInParent] + 12) % 12 }
    }
}
