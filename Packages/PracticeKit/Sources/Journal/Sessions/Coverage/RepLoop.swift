import Foundation

/// The loop a rep was played over, in seconds of its song.
public struct RepLoop: Equatable, Sendable {
    /// Where the loop starts and ends.
    public let seconds: ClosedRange<Double>
    /// Seconds an edge can move, less than which a loop is the same: a
    /// bar of the song when played, so a loop nudged by a beat is, and one
    /// moved a bar along isn't.
    public let leeway: Double

    /// The loop over `seconds`, the same within `leeway`.
    public init(seconds: ClosedRange<Double>, leeway: Double) {
        self.seconds = seconds
        self.leeway = leeway
    }

    /// Whether `other` is the same passage: each edge moved less than
    /// this loop's leeway.
    func isSame(as other: ClosedRange<Double>) -> Bool {
        abs(seconds.lowerBound - other.lowerBound) < leeway
            && abs(seconds.upperBound - other.upperBound) < leeway
    }
}
