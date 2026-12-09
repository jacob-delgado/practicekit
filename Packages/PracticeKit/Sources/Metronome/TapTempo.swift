import Foundation

/// Tap tempo: the tempo of the last few taps, a stray one left out. A
/// pause of more than two seconds starts over.
public struct TapTempo: Sendable {
    private var taps: [TimeInterval] = []
    private let minimumTaps: Int
    private static let resetAfter: TimeInterval = 2
    /// Enough taps that a stray one among them still leaves as many
    /// agreeing gaps as the fewest taps ask for.
    private static let remembered = 6

    /// No taps yet; a tempo from `minimumTaps` taps on, at least two, once
    /// that many taps' gaps agree.
    public init(minimumTaps: Int = 2) {
        self.minimumTaps = max(minimumTaps, 2)
    }

    /// How many taps the tempo is from: those since the last pause, up to
    /// the last six.
    public var tapCount: Int { taps.count }

    /// Records a tap at `time` (seconds) and returns the tempo once enough
    /// gaps between taps agree, unrounded, for its user to round once,
    /// after any working out: the mean of the gaps near their median, so a
    /// stray tap between beats or a beat not tapped is left out rather than
    /// taken for the beat.
    public mutating func tap(at time: TimeInterval) -> Double? {
        if let last = taps.last, time - last > Self.resetAfter { taps.removeAll() }
        taps.append(time)
        if taps.count > Self.remembered { taps.removeFirst() }
        let gaps = zip(taps.dropFirst(), taps).map { $0 - $1 }.sorted()
        guard !gaps.isEmpty else { return nil }
        let median = gaps[gaps.count / 2]
        let steady = gaps.filter { abs($0 - median) <= median * Self.leeway }
        guard steady.count >= minimumTaps - 1 else { return nil }
        let interval = steady.reduce(0, +) / Double(steady.count)
        return 60 / interval
    }

    /// How far a gap may be from the median, as a share of it, and count.
    private static let leeway = 0.25
}
