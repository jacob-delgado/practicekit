/// A major key and what goes with it on the circle of fifths: its sharps
/// or flats, its relative minor, its neighbors and its seven chords.
public struct Key: Hashable, Sendable {
    /// The tonic.
    public let tonic: PitchClass

    /// The major key on `tonic`.
    public init(_ tonic: PitchClass) {
        self.tonic = tonic
    }

    /// The circle of fifths, clockwise from C: each key a fifth above the one
    /// before.
    public static let circle: [Key] = (0..<12).map { Key(PitchClass($0 * 7)) }

    /// Sharps (positive) or flats (negative) in the key signature, spelled
    /// the usual way: G has one sharp, F one flat, F♯ six sharps, D♭ five
    /// flats.
    public var accidentals: Int {
        let steps = (Self.circle.firstIndex(of: self) ?? 0)
        return steps <= 6 ? steps : steps - 12
    }

    /// Whether the key is written with flats.
    public var usesFlats: Bool { accidentals < 0 }

    /// "G major", "B♭ major".
    public var name: String { "\(tonicName) major" }

    /// The relative minor's tonic: a minor third below.
    public var relativeMinor: PitchClass { PitchClass(tonic.value - 3) }

    /// The relative minor's tonic as the key writes it (D♯ in F♯ major).
    public var relativeMinorName: String { spelledScale[5] }

    /// The keys beside it on the circle: a fifth below (IV) and above (V).
    public var neighbors: (subdominant: Key, dominant: Key) {
        (Key(PitchClass(tonic.value + 5)), Key(PitchClass(tonic.value + 7)))
    }

    /// The seven chords built on the scale: I ii iii IV V vi vii°.
    public var chords: [Chord] {
        let scale = Scale(key: tonic, type: .major).pitchClasses
        let qualities: [ChordQuality] = [
            .major, .minor, .minor, .major, .major, .minor, .diminished,
        ]
        return zip(scale, qualities).map { Chord(root: $0, quality: $1) }
    }

    /// The Roman numeral of each chord, in order.
    public static let numerals = ["I", "ii", "iii", "IV", "V", "vi", "vii°"]

    /// The chord symbol of `chord` spelled for this key: "B♭" in F, not
    /// "A♯"; "E♯dim" in F♯.
    public func symbol(_ chord: Chord) -> String {
        let scale = Scale(key: tonic, type: .major).pitchClasses
        let root =
            scale.firstIndex(of: chord.root).map { spelledScale[$0] }
            ?? chord.root.name(flats: usesFlats)
        return root + chord.quality.rawValue
    }
}
