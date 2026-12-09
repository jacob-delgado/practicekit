/// How the hand plays a scale's position: where the first finger starts,
/// where the hand moves as it reaches a string, and which strings stretch
/// over two whole steps, fingers 1, 2 and 4.
public struct HandGuide: Hashable, Sendable {
    /// The hand moving as it reaches a string: up the neck, or down when
    /// negative.
    public struct Move: Hashable, Sendable {
        /// The string it reaches, 1 (high E) to 6 (low E).
        public let string: Int
        /// How far, in frets.
        public let frets: Int

        /// A move of `frets` as the hand reaches `string`.
        public init(string: Int, frets: Int) {
            self.string = string
            self.frets = frets
        }
    }

    /// The lowest string with a fretted note, where the hand starts.
    public let startString: Int
    /// The fret under the first finger on that string.
    public let start: Int
    /// The moves, from the low strings to the high.
    public let moves: [Move]
    /// The strings, low to high, whose three notes span two whole steps.
    public let stretches: [Int]
    /// The fingers the position uses, first finger first: in the open
    /// position, the frets it reaches.
    public let fingers: [Int]
}

extension Fretboard {
    /// How the hand plays `scale` in `position`, read from its fingers:
    /// the first finger sits a finger's number of frets behind each note.
    public static func hand(for scale: Scale, in position: ScalePosition) -> HandGuide {
        let notes = notes(of: scale, in: position).inPosition.filter { $0.fret > 0 }
        let places = (1...6).reversed().compactMap { string -> (string: Int, fret: Int)? in
            guard let first = notes.filter({ $0.string == string }).min(by: { $0.fret < $1.fret }),
                let finger = first.finger
            else { return nil }
            return (string, first.fret - finger + 1)
        }
        let start = places.first?.fret ?? 1
        let startString = places.first?.string ?? 6
        var moves: [HandGuide.Move] = []
        var hand = start
        for place in places.dropFirst() where place.fret != hand {
            moves.append(HandGuide.Move(string: place.string, frets: place.fret - hand))
            hand = place.fret
        }
        let stretches = (1...6).reversed().filter { string in
            let frets = notes.filter { $0.string == string }.map(\.fret).sorted()
            return frets.count == 3 && frets[2] - frets[0] == 4
        }
        let fingers = Set(notes.compactMap(\.finger)).sorted()
        return HandGuide(
            startString: startString, start: start, moves: moves, stretches: stretches,
            fingers: fingers)
    }
}

extension Fretboard {
    /// Whether `scale`'s open position is its position 1's shape with the
    /// nut where the first finger would be: E minor pentatonic open is the
    /// box 1 learned at fret 5 for A minor.
    public static func isPositionOneAtTheNut(_ scale: Scale) -> Bool {
        shape(of: scale, in: .open) == shape(of: scale, in: .number(1))
    }

    /// Each note of `scale` in `position` as its string and its fret above
    /// the position's lowest.
    private static func shape(of scale: Scale, in position: ScalePosition) -> Set<[Int]> {
        let notes = notes(of: scale, in: position).inPosition
        let lowest = notes.map(\.fret).min() ?? 0
        return Set(notes.map { [$0.string, $0.fret - lowest] })
    }
}
