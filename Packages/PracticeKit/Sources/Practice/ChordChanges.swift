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

    /// "G to D", as the person reads it.
    public var name: String { "\(from.symbol) to \(to.symbol)" }

    /// The change `id` names, as ``id`` writes it; nil for an id that
    /// names none.
    public init?(id: String) {
        let symbols = id.split(separator: "→", omittingEmptySubsequences: false)
        guard symbols.count == 2, let from = Chord(symbol: String(symbols[0])),
            let to = Chord(symbol: String(symbols[1]))
        else { return nil }
        self.init(from: from, to: to)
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

    /// The longest a suggested loop can be: two bars of four chords.
    private static let longestLoop = 8

    /// The run of chords that repeats over the most of `chords`, the chords
    /// found through a song: its verse or chorus, to drill. A shorter loop
    /// wins a tie, and a loop never ends on the chord it starts with. Nil
    /// when nothing repeats.
    public static func mostRepeatedLoop(in chords: [Chord]) -> [Chord]? {
        guard chords.count >= 4 else { return nil }
        var best: (loop: ArraySlice<Chord>, covered: Int)?
        for length in 2...min(longestLoop, chords.count / 2) {
            for start in 0...(chords.count - length) {
                let loop = chords[start..<start + length]
                guard loop.first != loop.last else { continue }
                let times = repeats(of: loop, in: chords)
                guard times >= 2, times * length > best?.covered ?? 0 else { continue }
                best = (loop, times * length)
            }
        }
        return best.map { Array($0.loop) }
    }

    /// How many times `loop` plays through `chords`, without overlapping.
    private static func repeats(of loop: ArraySlice<Chord>, in chords: [Chord]) -> Int {
        var times = 0
        var index = 0
        while index + loop.count <= chords.count {
            if chords[index..<index + loop.count].elementsEqual(loop) {
                times += 1
                index += loop.count
            } else {
                index += 1
            }
        }
        return times
    }
}
