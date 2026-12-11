/// Setting a loop with Set Loop Start ([) and Set Loop End (]): nothing,
/// a start waiting for its end, or a loop. One value, so a start can never
/// sit inside a different loop.
public enum LoopMarker: Equatable, Sendable {
    /// No loop and no start marked.
    case none
    /// A start marked at this many seconds, waiting for an end.
    case startMarked(Double)
    /// Looping this range of seconds.
    case looping(ClosedRange<Double>)

    /// The looped range, if looping.
    public var range: ClosedRange<Double>? {
        if case .looping(let range) = self { range } else { nil }
    }

    /// The start marked, in seconds, while it waits for an end.
    public var markedStart: Double? {
        if case .startMarked(let start) = self { start } else { nil }
    }

    /// Marks the start at `seconds`: while looping, the loop starts there if
    /// that is before its end; otherwise the start waits for an end.
    public mutating func markStart(at seconds: Double) {
        if case .looping(let range) = self, seconds < range.upperBound {
            self = .looping(seconds...range.upperBound)
        } else {
            self = .startMarked(seconds)
        }
    }

    /// Marks the end at `seconds` and returns the loop's start, or nil when
    /// the end would not be after the start (from the marked start, the
    /// current loop's start, or the beginning of the song).
    @discardableResult
    public mutating func markEnd(at seconds: Double) -> Double? {
        let start: Double =
            switch self {
            case .none: 0
            case .startMarked(let start): start
            case .looping(let range): range.lowerBound
            }
        guard seconds > start else { return nil }
        self = .looping(start...seconds)
        return start
    }

    /// Loops `range`, or stops looping when nil.
    public mutating func set(_ range: ClosedRange<Double>?) {
        self = range.map(LoopMarker.looping) ?? .none
    }

    /// A loop's two edges.
    public enum Edge: Sendable {
        case start, end
    }

    /// The shortest loop a nudge leaves, in seconds.
    public static let shortest = 0.1

    /// Moves `edge` of the loop by `seconds` (earlier when negative), kept
    /// inside a song `songLength` long and never shorter than ``shortest``.
    /// Nothing happens without a loop.
    public mutating func nudge(_ edge: Edge, by seconds: Double, songLength: Double) {
        guard let range else { return }
        switch edge {
        case .start:
            let start = min(max(0, range.lowerBound + seconds), range.upperBound - Self.shortest)
            self = .looping(max(0, start)...range.upperBound)
        case .end:
            let end = max(
                min(songLength, range.upperBound + seconds), range.lowerBound + Self.shortest)
            self = .looping(range.lowerBound...end)
        }
    }
}
