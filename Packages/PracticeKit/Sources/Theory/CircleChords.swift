/// One of a key's seven chords where it sits on the circle of fifths: a
/// major chord on the outer ring at its own key's place, a minor one on
/// the inner ring at its relative major's, and the diminished one
/// innermost, beside the minor on its root. The six are one wedge three
/// places wide, as players read the circle: G major's G with C and D
/// either side, and Em, Am and Bm inside them; F♯dim sits innermost
/// beside F♯m, a place past them.
public struct CircleChord: Hashable, Sendable {
    /// The circle's ring a chord sits on.
    public enum Ring: Hashable, Sendable {
        /// The major keys' ring.
        case outer
        /// The relative minors' ring.
        case inner
        /// Inside the minors, for the diminished chord.
        case innermost

        /// The ring a chord of `quality` sits on: by its third and fifth,
        /// so a seventh sits where its triad does; one with no third, a
        /// power or suspended chord, where its root's major key does.
        init(for quality: ChordQuality) {
            switch quality {
            case .major, .dominant7, .major7, .sixth, .add9, .sus2, .sus4, .power: self = .outer
            case .minor, .minor7: self = .inner
            case .diminished, .minor7Flat5: self = .innermost
            }
        }
    }

    /// Its place round the circle, as ``Key/circle`` counts them: C is 0,
    /// G 1, F 11.
    public let place: Int
    /// The ring it sits on.
    public let ring: Ring
    /// The chord, numbered and spelled as the key's chord row has it.
    public let chord: ModeChord
    /// What VoiceOver hears after the chord's own name on the circle:
    /// "the flat 3 chord of E minor".
    public let role: String
}

extension Key {
    /// The seven chords of the key on `ring` where each sits on the
    /// circle, in the key's own order (I to vii°, or a minor's i to ♭VII).
    public func circleChords(on ring: Ring) -> [CircleChord] {
        let scale = scale(on: ring)
        return scale.chords().map { chord in
            let root = chord.chord.root
            let ring = CircleChord.Ring(for: chord.chord.quality)
            let place = Key.circle.firstIndex {
                ring == .outer ? $0.tonic == root : $0.relativeMinor == root
            }
            let degree = Spelling.spoken(numeral: chord.numeral)
            return CircleChord(
                place: place ?? 0, ring: ring, chord: chord,
                role: Spelling.spoken("the \(degree) chord of \(scale.everydayName)"))
        }
    }
}

/// One of the circle's twenty-four keys as it is drawn while a key is
/// chosen: the key it chooses, its name large and the same notes' other
/// name small, and which of the chosen key's chords it is, if one.
public struct CircleKey: Hashable, Sendable {
    /// Its place round the circle, as ``Key/circle`` counts them.
    public let place: Int
    /// The major keys' ring, or the relative minors'.
    public let ring: Key.Ring
    /// The key it chooses on ``ring``: its major, or its relative minor.
    public let key: Key
    /// The same notes' other key, where both are real keys: D♭ beside C♯.
    public let otherKey: Key?
    /// Its name, large: as the chosen key's chord row writes the chord
    /// where it is one of them ("C♯" beside F♯ major, "G♯" beside C♯
    /// major, where no G♯ major is drawn), else as the circle writes it.
    public let name: String
    /// The same notes' other name, small, where they have one: "D♭"
    /// under C♯, "A♭" under G♯.
    public let otherName: String?
    /// Which of the chosen key's chords it is, if one.
    public let chord: CircleChord?
}

extension Key {
    /// The circle's keys, each major then its relative minor, place by
    /// place, as they are drawn while this key is chosen on `ring`, so
    /// one wedge is written as the key's chord row writes it, never in
    /// sharps and flats at once.
    public func circleKeys(on ring: Ring) -> [CircleKey] {
        let chords = circleChords(on: ring)
        let rings: [(key: Ring, onCircle: CircleChord.Ring)] = [
            (.major, .outer), (.relativeMinor, .inner),
        ]
        return Key.circle.indices.flatMap { place in
            rings.map { pair in
                Self.circleKey(
                    at: place, on: pair.key,
                    chord: chords.first { $0.place == place && $0.ring == pair.onCircle })
            }
        }
    }

    /// The key at `place` on `ring`, named for `chord` where it is one of
    /// the chosen key's.
    private static func circleKey(at place: Int, on ring: Ring, chord: CircleChord?) -> CircleKey {
        let circleKey = circle[place]
        let spellings = [circleKey] + [circleKey.enharmonic].compactMap(\.self)
        let name = { (key: Key) in ring == .major ? key.tonicName : key.relativeMinorName + "m" }
        let wanted = chord?.chord.name ?? name(circleKey)
        guard let key = spellings.first(where: { name($0) == wanted }) else {
            return CircleKey(
                place: place, ring: ring, key: circleKey, otherKey: nil, name: wanted,
                otherName: name(circleKey), chord: chord)
        }
        let other = spellings.first { $0 != key }
        return CircleKey(
            place: place, ring: ring, key: key, otherKey: other, name: wanted,
            otherName: other.map(name), chord: chord)
    }
}
