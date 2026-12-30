/// A major key and what goes with it on the circle of fifths: its sharps
/// or flats, its relative minor, its neighbors and its seven chords.
public struct Key: Hashable, Sendable {
    /// The tonic.
    public let tonic: PitchClass
    /// The tonic as written when it isn't the circle's usual spelling: G♭
    /// for the key the circle writes F♯.
    let spelling: String?

    /// The major key on `tonic`, spelled as the circle writes it: D♭, not
    /// C♯; F♯, not G♭.
    public init(_ tonic: PitchClass) {
        self.tonic = tonic
        spelling = nil
    }

    /// The major key whose tonic is written `name`: "G♭" is G♭ major, the
    /// same notes as F♯ major written with six flats.
    public init?(named name: String) {
        guard let tonic = PitchClass(name: name) else { return nil }
        self.tonic = tonic
        spelling = name == Key(tonic).tonicName ? nil : name
    }

    /// The circle of fifths, clockwise from C: each key a fifth above the one
    /// before.
    public static let circle: [Key] = (0..<12).map { Key(PitchClass($0 * 7)) }

    /// The places round ``circle`` from one key's tonic to another's the
    /// short way: positive clockwise, negative counterclockwise, and a
    /// half turn counterclockwise.
    public static func circlePlaces(from start: PitchClass, to end: PitchClass) -> Int {
        let index = { (tonic: PitchClass) in circle.firstIndex { $0.tonic == tonic } ?? 0 }
        return (index(end) - index(start) + 18) % 12 - 6
    }

    /// Every major key with a key signature: the circle's twelve, then the
    /// three written either way, G♭ (beside F♯), C♯ (beside D♭) and C♭
    /// (beside B).
    public static let all: [Key] = circle + ["G♭", "C♯", "C♭"].compactMap(Key.init(named:))

    /// The same notes written the other way, where both are real keys:
    /// F♯ and G♭, D♭ and C♯, B and C♭.
    public var enharmonic: Key? {
        let pairs = [("F♯", "G♭"), ("D♭", "C♯"), ("B", "C♭")]
        for (one, other) in pairs {
            if tonicName == one { return Key(named: other) }
            if tonicName == other { return Key(named: one) }
        }
        return nil
    }

    /// Sharps (positive) or flats (negative) in the key signature, counted
    /// in its scale: G has one sharp, F one flat, F♯ six sharps, G♭ six
    /// flats.
    public var accidentals: Int {
        spelledScale.reduce(0) { count, note in
            count
                + note.reduce(0) { total, mark in
                    switch mark {
                    case "♯": total + 1
                    case "𝄪": total + 2
                    case "♭": total - 1
                    case "𝄫": total - 2
                    default: total
                    }
                }
        }
    }

    /// Whether the key is written with flats.
    public var usesFlats: Bool { accidentals < 0 }

    /// Its count of sharps or flats as the circle marks it: "1♯", "6♭";
    /// nil for C, which has none.
    public var signatureMark: String? {
        accidentals == 0 ? nil : "\(abs(accidentals))\(usesFlats ? "♭" : "♯")"
    }

    /// "G major", "B♭ major".
    public var name: String { "\(tonicName) major" }

    /// The relative minor's tonic: a minor third below.
    public var relativeMinor: PitchClass { PitchClass(tonic.value - 3) }

    /// The relative minor's tonic as the key writes it (D♯ in F♯ major).
    public var relativeMinorName: String { spelledScale[5] }

    /// The keys a fifth below (IV) and above (V), spelled by letter where
    /// that is a key with a signature: F♯'s dominant is C♯ major, though the
    /// circle writes those notes D♭; C♯'s is A♭ major, as G♯ major would
    /// need a double sharp.
    public var neighbors: (subdominant: Key, dominant: Key) {
        func key(_ steps: Int, _ semitones: Int) -> Key {
            let pitch = PitchClass(tonic.value + semitones)
            let name = Spelling.name(pitch, stepsAbove: tonicName, steps: steps)
            return Key.all.first { $0.tonicName == name } ?? Key(pitch)
        }
        return (key(3, 5), key(4, 7))
    }

    /// The IV and V chords, as the key writes them, each with its
    /// neighbor key's name where that key is written the other way:
    /// "F♯" and "G♯ (the same as A♭)" in C♯ major.
    public var neighborChords: [String] {
        let pairs = zip([chords[3], chords[4]], [neighbors.subdominant, neighbors.dominant])
        return pairs.map { chord, neighbor in
            let name = symbol(chord)
            return name == neighbor.tonicName ? name : "\(name) (the same as \(neighbor.tonicName))"
        }
    }

    /// The seven chords built on the scale: I ii iii IV V vi vii°.
    public var chords: [Chord] {
        let scale = Scale(key: tonic, type: .major).pitchClasses
        let qualities: [ChordQuality] = [
            .major, .minor, .minor, .major, .major, .minor, .diminished,
        ]
        return zip(scale, qualities).map { Chord(root: $0, quality: $1) }
    }

    /// I, IV, V, I: home, away and home again, as the key's chords.
    public var cadence: [Chord] {
        [0, 3, 4, 0].map { chords[$0] }
    }

    /// The Roman numeral of each chord, in order.
    public static let numerals = ["I", "ii", "iii", "IV", "V", "vi", "vii°"]

    /// The chord symbol of `chord` spelled for this key: "B♭" in F, not
    /// "A♯"; "E♯dim" in F♯.
    public func symbol(_ chord: Chord) -> String {
        let scale = Scale(key: tonic, type: .major).pitchClasses
        let root =
            scale.firstIndex(of: chord.root).map { spelledScale[$0] }
            ?? Spelling.degreeName(ofRootOf: chord, home: tonic, homeName: tonicName)
            ?? chord.root.name(flats: usesFlats)
        return root + chord.quality.rawValue
    }
}

extension Key {
    /// Whether `chord` belongs to the key for a change to practice: all its
    /// notes in the scale, or the relative minor's V, V7 or vii°.
    fileprivate func holdsForAChange(_ chord: Chord) -> Bool {
        ModalScale(home: tonic, mode: .ionian).holds(chord)
            || ModalScale(home: relativeMinor, mode: .aeolian).holds(chord)
    }
}

extension Chord {
    /// Whether a change between this chord and `other`, either way, sounds
    /// right to practice: both in one major key (counting the relative
    /// minor's V, V7 and vii°), a seventh chord and the chord a fourth above it
    /// (V7 to I), or two of a blues' I, IV and V with a seventh among them.
    public func pairsWell(with other: Chord) -> Bool {
        guard self != other else { return false }
        let pair = [self, other]
        return (0..<12).contains { tonic in
            pair.allSatisfy(Key(PitchClass(tonic)).holdsForAChange)
        }
            || resolvesUpAFourth(to: other) || other.resolvesUpAFourth(to: self)
            || Self.isBlues(pair)
    }

    private func resolvesUpAFourth(to other: Chord) -> Bool {
        quality == .dominant7 && other.root == PitchClass(root.value + 5)
    }

    /// Two major or seventh chords, one a seventh, on a key's I, IV and V.
    private static func isBlues(_ pair: [Chord]) -> Bool {
        guard pair.contains(where: { $0.quality == .dominant7 }),
            pair.allSatisfy({ $0.quality == .major || $0.quality == .dominant7 })
        else { return false }
        return (0..<12).contains { tonic in
            let degrees = [0, 5, 7].map { PitchClass(tonic + $0) }
            return pair.allSatisfy { degrees.contains($0.root) }
        }
    }
}

extension PitchClass {
    /// The note as the circle of fifths writes it, a black key's other
    /// name after: "D♭/C♯", "F♯/G♭", "A". Names a note the same whatever
    /// key or mode it is heard in.
    public var bothNames: String {
        let written = Key(self).tonicName
        let other = [name(flats: false), name(flats: true)].first { $0 != written }
        return other.map { "\(written)/\($0)" } ?? written
    }
}

extension Key {
    /// What fits over every song in the key's notes, its relative minor's
    /// and modes' too: the minor pentatonic box 1 the Keys lessons lean
    /// on, on the relative minor's home, and where it sits; at fret 12,
    /// E minor's, open as well, where most beginners first learn it.
    public var boxThatFitsItsSongs: String {
        let pentatonic = Scale(key: relativeMinor, type: .minorPentatonic)
        let fret = Fretboard.frets(of: pentatonic, in: .number(1)).lowerBound
        let place = fret == 12 ? "fret 12 (or open, from fret 0)" : "fret \(fret)"
        return
            "Over any of these, your minor pentatonic box 1 fits at \(place): \(relativeMinorName) minor pentatonic."
    }
}
