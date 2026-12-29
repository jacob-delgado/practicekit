extension Key {
    /// The circle of fifths' two rings: a key's place shows its major
    /// outside and its relative minor inside, the same notes from
    /// another home.
    public enum Ring: Hashable, Sendable {
        /// The major key, on the outer ring.
        case major
        /// Its relative minor, on the inner ring: E minor at G major's
        /// place.
        case relativeMinor

        /// The mode its scale is: the major's Ionian, the minor's
        /// Aeolian.
        public var mode: Mode {
            switch self {
            case .major: .ionian
            case .relativeMinor: .aeolian
            }
        }
    }

    /// The key on `ring` as a scale, spelled as the key is: G major, or
    /// at G's place on the inner ring, E minor.
    public func scale(on ring: Ring) -> ModalScale { mode(ring.mode) }

    /// What the Keys view says beside the circle of the key on `ring`,
    /// from its own home: its sharps or flats, the key on the other ring,
    /// the neighbors on its ring and their chords, its IV and V, or a
    /// minor's iv and v.
    public func summary(on ring: Ring) -> String {
        let (below, above) = neighbors
        switch ring {
        case .major:
            return
                "\(signatureNameAsPlayed). Relative minor: \(scale(on: .relativeMinor).everydayName). Beside it on the circle: \(below.named(on: ring)), a fifth below, and \(above.named(on: ring)), a fifth above. Their chords, \(neighborChords[0]) and \(neighborChords[1]), are its IV and V."
        case .relativeMinor:
            let chords = minorNeighborChords
            return
                "\(signatureNameAsPlayed). Relative major: \(name). Beside it on the circle: \(below.named(on: ring)), a fifth below, and \(above.named(on: ring)), a fifth above. Their chords, \(chords[0]) and \(chords[1]), are its iv and v. \(majorFive)"
        }
    }

    /// The relative minor's V, as most songs in it play it: "Many songs in
    /// E minor play B or B7, the V, in place of Bm: its D♯ leads up to E."
    /// Its leading tone and its chords say where they are played where they
    /// have no fret of their own: "E♯ or E♯7 (played as F and F7)", "its
    /// G𝄪 (played as A)".
    private var majorFive: String {
        let minor = scale(on: .relativeMinor)
        let major = minor.homeMajor
        let (five, seven) = (major.chords()[4].name, major.chords(sevenths: true)[4].name)
        let played = [five, seven].compactMap(Spelling.playedAs)
        let fives =
            "\(five) or \(seven)"
            + (played.isEmpty ? "" : " (played as \(played.joined(separator: " and ")))")
        return
            "Many songs in \(minor.everydayName) play \(fives), the V, in place of \(minor.chords()[4].name): its \(Spelling.played(major.notes[6])) leads up to \(minor.notes[0])."
    }

    /// The key on `ring`, with the circle's spelling where that is written
    /// the other way: "C♯ major (the same notes as D♭ major)", "A♯ minor
    /// (the same notes as B♭ minor)".
    private func named(on ring: Ring) -> String {
        let circle = Key(tonic)
        let name = scale(on: ring).everydayName
        return circle == self
            ? name : "\(name) (the same notes as \(circle.scale(on: ring).everydayName))"
    }

    /// The relative minor's iv and v chords, as it writes them, each with
    /// its neighbor's home where that is written the other way: "E♯m (the
    /// same as Fm)" in A♯ minor, whose minor a fifth above is F minor.
    private var minorNeighborChords: [String] {
        let chords = scale(on: .relativeMinor).chords()
        let homes = [neighbors.subdominant, neighbors.dominant].map {
            $0.scale(on: .relativeMinor).notes[0]
        }
        return zip([chords[3], chords[4]], homes).map { chord, home in
            let neighbor = home + chord.chord.quality.rawValue
            return chord.name == neighbor ? chord.name : "\(chord.name) (the same as \(neighbor))"
        }
    }
}
