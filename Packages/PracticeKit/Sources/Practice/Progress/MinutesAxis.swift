/// The minutes chart's axis (docs/design.md, *Progress*): from zero to a
/// gridline at least half a step above the most minutes practiced or
/// planned on a day, as the tempo axis leaves room above its fastest, so
/// the note a pointed-at day shows at the plot's top sits above the
/// tallest bar and plan, not on them.
public struct MinutesAxis: Equatable, Sendable {
    /// The axis's top, a gridline.
    public let top: Int
    /// The minutes between gridlines.
    public let step: Int

    /// An axis whose top and step are already known.
    public init(top: Int, step: Int) {
        self.top = top
        self.step = step
    }

    /// The axis over days whose most minutes, practiced or planned, are
    /// `highest`: the smallest round step that keeps to four, so the
    /// gridlines' labels stay few and plain.
    public init(highest: Double) {
        let step =
            Self.steps.first { Self.top(above: highest, step: $0) / $0 <= Self.mostSteps }
            ?? Self.steps[Self.steps.count - 1]
        self.init(top: Self.top(above: highest, step: step), step: step)
    }

    private static let steps = [1, 2, 5, 10, 15, 30, 60, 120, 240]
    private static let mostSteps = 4

    /// The first gridline half a step or more above `highest`.
    private static func top(above highest: Double, step: Int) -> Int {
        let room = max(highest, 0) + Double(step) / 2
        return Int((room / Double(step)).rounded(.up)) * step
    }
}
