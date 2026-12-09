import Foundation

/// Tap tempo: the tempo of the taps since the last pause, a stray one left
/// out, steadier with each tap. A pause of more than two seconds starts
/// over.
public struct TapTempo: Sendable {
    private var taps: [TimeInterval] = []
    private let minimumTaps: Int
    private static let resetAfter: TimeInterval = 2
    /// Enough taps for the tempo to settle: a line through sixteen beats
    /// moves little for a tap a little off.
    private static let remembered = 16

    /// No taps yet; a tempo from `minimumTaps` taps on, at least two, once
    /// that many taps' gaps agree.
    public init(minimumTaps: Int = 2) {
        self.minimumTaps = max(minimumTaps, 2)
    }

    /// How many taps the tempo is from: those since the last pause, up to
    /// the last sixteen.
    public var tapCount: Int { taps.count }

    /// Records a tap at `time` (seconds) and returns the tempo once enough
    /// gaps between taps agree, unrounded, for its user to round once,
    /// after any working out. A gap far from the median is left out, so a
    /// stray tap between beats or a beat not tapped isn't taken for the
    /// beat; the beat is the slope of the line that best fits the time of
    /// each of the rest against its beat number, so every tap counts, not
    /// only the first and last.
    public mutating func tap(at time: TimeInterval) -> Double? {
        if let last = taps.last, time - last > Self.resetAfter { taps.removeAll() }
        taps.append(time)
        if taps.count > Self.remembered { taps.removeFirst() }
        let gaps = zip(taps.dropFirst(), taps).map { $0 - $1 }
        guard !gaps.isEmpty else { return nil }
        let median = gaps.sorted()[gaps.count / 2]
        let agrees = gaps.map { abs($0 - median) <= median * Self.leeway }
        guard agrees.count(where: \.self) >= minimumTaps - 1 else { return nil }
        let beat = Self.beat(of: Self.runs(of: taps, agreeing: agrees))
        return beat.map { 60 / $0 }
    }

    /// How far a gap may be from the median, as a share of it, and count.
    private static let leeway = 0.25

    /// `taps` split where a gap doesn't agree (`agrees[i]` is the gap after
    /// tap `i`): each run's taps are a beat apart.
    private static func runs(of taps: [TimeInterval], agreeing agrees: [Bool]) -> [[TimeInterval]] {
        var runs: [[TimeInterval]] = [[taps[0]]]
        for (index, agreed) in agrees.enumerated() {
            if agreed {
                runs[runs.count - 1].append(taps[index + 1])
            } else {
                runs.append([taps[index + 1]])
            }
        }
        return runs
    }

    /// The seconds a beat, by least squares: the one slope of time against
    /// beat number that best fits every run, each from where it starts, so
    /// a gap left out only splits the line. Nil without two taps in a run.
    private static func beat(of runs: [[TimeInterval]]) -> TimeInterval? {
        var covariance = 0.0
        var variance = 0.0
        for run in runs where run.count > 1 {
            let meanBeat = Double(run.count - 1) / 2
            let meanTime = run.reduce(0, +) / Double(run.count)
            for (number, time) in run.enumerated() {
                covariance += (Double(number) - meanBeat) * (time - meanTime)
                variance += (Double(number) - meanBeat) * (Double(number) - meanBeat)
            }
        }
        return variance > 0 ? covariance / variance : nil
    }
}
