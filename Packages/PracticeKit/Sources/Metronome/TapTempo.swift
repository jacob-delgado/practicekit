import Foundation

/// Tap tempo: the tempo of the last few taps. A pause of more than two
/// seconds starts over.
public struct TapTempo: Sendable {
    private var taps: [TimeInterval] = []
    private static let resetAfter: TimeInterval = 2
    private static let remembered = 5

    /// No taps yet.
    public init() {}

    /// Records a tap at `time` (seconds) and returns the tempo once there are
    /// two taps, rounded to a whole BPM.
    public mutating func tap(at time: TimeInterval) -> Double? {
        if let last = taps.last, time - last > Self.resetAfter { taps.removeAll() }
        taps.append(time)
        if taps.count > Self.remembered { taps.removeFirst() }
        guard let first = taps.first, let last = taps.last, taps.count >= 2 else { return nil }
        let interval = (last - first) / Double(taps.count - 1)
        return (60 / interval).rounded()
    }
}
