/// How far a song is moved from the key it was recorded in: whole
/// semitones, which on a guitar are frets, up when positive. Saved as the
/// bare number of semitones.
public struct KeyShift: Hashable, Sendable, Strideable, Codable {
    /// Semitones up; negative is down.
    public let semitones: Int

    /// A move of `semitones`, up when positive.
    public init(semitones: Int) {
        self.semitones = semitones
    }

    /// The song as recorded.
    public static let none = KeyShift(semitones: 0)

    /// `semitones` higher.
    public static func up(_ semitones: Int) -> KeyShift { KeyShift(semitones: semitones) }

    /// `semitones` lower.
    public static func down(_ semitones: Int) -> KeyShift { KeyShift(semitones: -semitones) }

    /// How far the player moves a song: an octave either way.
    public static let playable = down(12)...up(12)

    /// One semitone higher, as Key Up moves it: never past an octave.
    public var raised: KeyShift {
        min(KeyShift(semitones: semitones + 1), Self.playable.upperBound)
    }

    /// One semitone lower, as Key Down moves it: never past an octave.
    public var lowered: KeyShift {
        max(KeyShift(semitones: semitones - 1), Self.playable.lowerBound)
    }

    /// This move less `frets`: a song shifted up 2 played behind a capo on
    /// fret 2 is played in the recording's shapes.
    public func down(by frets: Int) -> KeyShift { KeyShift(semitones: semitones - frets) }

    /// The move in words, as a run played with it is named: "a half step
    /// up", "a whole step down", "3 half steps up", "an octave down"; nil
    /// for the song as recorded. Any shift a file holds is said, past
    /// what Key offers too.
    public var said: String? {
        guard semitones != 0 else { return nil }
        let steps =
            switch semitones.magnitude {
            case 1: "a half step"
            case 2: "a whole step"
            case 12: "an octave"
            case let count: "\(count) half steps"
            }
        return "\(steps) \(semitones > 0 ? "up" : "down")"
    }

    /// Whether a song moved by this plays in the band's key on a guitar
    /// that `bandsKey` makes up for: as recorded, or moved by just what
    /// the song's tuning or capo asks of that guitar (a song in E♭
    /// standard up a fret on a standard-tuned one), so the hands play the
    /// band's part fret for fret.
    public func isTheBandsKey(matching bandsKey: KeyShift) -> Bool {
        self == .none || self == bandsKey
    }

    /// The move back: what undoes this one.
    public var reversed: KeyShift { KeyShift(semitones: -semitones) }

    /// Whether `lhs` moves the song lower than `rhs`.
    public static func < (lhs: KeyShift, rhs: KeyShift) -> Bool { lhs.semitones < rhs.semitones }

    /// The frets from this move to `other`.
    public func distance(to other: KeyShift) -> Int { other.semitones - semitones }

    /// This move, `frets` higher.
    public func advanced(by frets: Int) -> KeyShift { KeyShift(semitones: semitones + frets) }

    /// Reads the bare number of semitones.
    public init(from decoder: any Decoder) throws {
        semitones = try decoder.singleValueContainer().decode(Int.self)
    }

    /// Writes the bare number of semitones.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(semitones)
    }
}
