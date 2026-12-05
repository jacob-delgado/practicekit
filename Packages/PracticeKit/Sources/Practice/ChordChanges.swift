import Theory

/// A change from one chord to the next.
public struct ChordChange: Hashable, Sendable {
    /// The chord changed from.
    public let from: Chord
    /// The chord changed to.
    public let to: Chord

    /// The change from `from` to `to`.
    public init(from: Chord, to: Chord) {
        self.from = from
        self.to = to
    }

    /// "G→D": the name its drills are recorded under.
    public var id: String { "\(from.symbol)→\(to.symbol)" }

    /// `id` spelled as ``Chord/symbol`` spells chords now: drills recorded
    /// as "A♭m→E" are G♯m to E. An id that isn't two chords stays as it is.
    public static func respelled(_ id: String) -> String {
        let parts = id.components(separatedBy: "→")
        guard parts.count == 2, let from = Chord(symbol: parts[0]), let to = Chord(symbol: parts[1])
        else { return id }
        return ChordChange(from: from, to: to).id
    }
}

/// A change of the song with how often it comes and the person's best
/// minute on it.
public struct RankedChange: Equatable, Sendable {
    /// The change.
    public let change: ChordChange
    /// How many times it comes in the progression.
    public let frequency: Int
    /// The best minute's count; nil before it was ever drilled.
    public let best: Int?

    /// `change`, coming `frequency` times, with `best` as its best minute.
    public init(change: ChordChange, frequency: Int, best: Int?) {
        self.change = change
        self.frequency = frequency
        self.best = best
    }
}

/// The song's chord changes, ranked by need (docs/design.md, *Guided step
/// views*): the slowest first, and among equals the most frequent.
public enum ChordChanges {
    /// The changes between neighbors in `progression`, and from the last
    /// chord back to the first as the song repeats; changes to the same
    /// chord are not changes. `best` is the best minute by change ID.
    public static func ranked(progression: [Chord], best: [String: Int]) -> [RankedChange] {
        guard progression.count > 1 else { return [] }
        let pairs = zip(progression, progression.dropFirst() + [progression[0]])
            .map { ChordChange(from: $0, to: $1) }
            .filter { $0.from != $0.to }
        var order: [ChordChange] = []
        var counts: [ChordChange: Int] = [:]
        for pair in pairs {
            if counts[pair] == nil { order.append(pair) }
            counts[pair, default: 0] += 1
        }
        let ranked = order.map {
            RankedChange(change: $0, frequency: counts[$0] ?? 0, best: best[$0.id])
        }
        return ranked.enumerated().sorted { lhs, rhs in
            let left = (lhs.element.best ?? 0, -lhs.element.frequency, lhs.offset)
            let right = (rhs.element.best ?? 0, -rhs.element.frequency, rhs.offset)
            return left < right
        }
        .map(\.element)
    }
}
