/// A song's full speed corrected from one tempo to another, in whole BPM,
/// as it moves a tempo kept at the old one: a run's, or a tempo goal's.
public struct FullSpeedChange: Equatable, Sendable {
    /// The full speed before, in whole BPM.
    public let old: Int
    /// The full speed after.
    public let new: Int

    /// The change from `old` to `new`; nil when they are the same, so
    /// nothing moves, or either isn't a tempo.
    public init?(from old: Int, to new: Int) {
        guard old > 0, new > 0, old != new else { return nil }
        self.old = old
        self.new = new
    }

    /// `bpm`, kept at the old full speed, at the new one: in proportion,
    /// and never across full speed, so a run below it isn't rounded up to
    /// a clean run at full speed. One at or past it stays there by itself.
    public func moved(_ bpm: Int) -> Int {
        let moved = Int((Double(bpm) * Double(new) / Double(old)).rounded())
        return bpm < old ? min(moved, new - 1) : moved
    }
}
