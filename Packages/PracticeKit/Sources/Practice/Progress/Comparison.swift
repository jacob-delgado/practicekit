/// One measure of getting better (docs/design.md, *Progress*): its values
/// in the last 7 days and the 30 before them, higher being better, and
/// what they say: nothing yet, how far from a verdict, or the verdict
/// with the figures behind it. A bare "About the same" gave a student
/// nothing to act on, and "from 0 recent and 0 earlier" said nothing.
public struct Comparison: Equatable, Sendable {
    /// The values of the last 7 days.
    public let recent: [Double]
    /// The values of the 30 days before them.
    public let before: [Double]

    /// `recent` values against `before`.
    public init(recent: [Double], before: [Double]) {
        self.recent = recent
        self.before = before
    }

    /// What the values say.
    public enum Reading: Equatable, Sendable {
        /// Nothing in either span to compare.
        case nothingYet
        /// Some, too few for a verdict: each span's count toward its floor
        /// (``Trend/floor``).
        case soFar(recent: SoFar, before: SoFar)
        /// The verdict, with each span's average.
        case verdict(Trend, recent: Double, before: Double)
    }

    /// The verdict.
    public var trend: Trend { .compare(recent: recent, before: before) }

    /// What the values say.
    public var reading: Reading {
        guard !recent.isEmpty || !before.isEmpty else { return .nothingYet }
        guard trend != .notEnoughYet else {
            return .soFar(
                recent: SoFar(recent.count, of: Trend.floor.recent),
                before: SoFar(before.count, of: Trend.floor.before))
        }
        return .verdict(trend, recent: Self.average(recent), before: Self.average(before))
    }

    /// "1 of 3 recent sessions and 4 of 5 earlier so far": how far
    /// `recent` and `before` are from a verdict, counting `things`, a
    /// plural, and naming only a span short of its floor.
    public static func said(recent: SoFar, before: SoFar, counting things: String) -> String {
        let recentShort = "\(recent.count) of \(recent.needed) recent \(things)"
        let beforeShort = "\(before.count) of \(before.needed) earlier"
        switch (recent.isEnough, before.isEnough) {
        case (false, false): return "\(recentShort) and \(beforeShort) so far"
        case (false, true): return "\(recentShort) so far"
        default: return "\(beforeShort) \(things) so far"
        }
    }

    /// "72% → 75%": a measure of shares, before then lately; nil before a
    /// verdict.
    public var sharesFigure: String? {
        guard case .verdict(_, let recent, let before) = reading else { return nil }
        return "\(Self.percent(before)) → \(Self.percent(recent))"
    }

    /// "4% faster than before", or `fewer` for a fall: a measure read
    /// against each item's own earlier average; nil before a verdict.
    public func changeFigure(more: String, fewer: String) -> String? {
        guard case .verdict(_, let recent, let before) = reading, before > 0 else { return nil }
        let change = Int(((recent / before - 1) * 100).rounded())
        switch change {
        case 0: return "The same as before"
        case 1...: return "\(change)% \(more) than before"
        default: return "\(-change)% \(fewer) than before"
        }
    }

    /// "4 of 6 clean, against 3 of 10 before": a measure of runs clean or
    /// not, each 1 or 0; nil before a verdict.
    public var cleanFigure: String? {
        guard case .verdict = reading else { return nil }
        let clean = { (values: [Double]) in values.filter { $0 >= 1 }.count }
        return
            "\(clean(recent)) of \(recent.count) clean, against \(clean(before)) of \(before.count) before"
    }

    private static func average(_ values: [Double]) -> Double {
        values.reduce(0, +) / Double(max(values.count, 1))
    }

    private static func percent(_ share: Double) -> String {
        "\(Int((share * 100).rounded()))%"
    }
}
