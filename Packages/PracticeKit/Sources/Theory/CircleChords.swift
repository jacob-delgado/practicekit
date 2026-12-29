/// One of a key's seven chords where it sits on the circle of fifths: a
/// major chord on the outer ring at its own key's place, a minor one on
/// the inner ring at its relative major's, and the diminished one
/// innermost, beside the minor on its root. Together they are one wedge,
/// as players read the circle: G major's G with C and D either side, Em,
/// Am and Bm inside them, and F♯dim beside Bm.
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
