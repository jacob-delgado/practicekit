import Foundation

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

    /// "1 of 3 sessions in the last 7 days and 4 of 5 in the 30 before,
    /// so far", or for days, "1 of 3 days in the last 7 and …": how far
    /// `recent` and `before` are from a verdict, counting `things`, a
    /// plural, naming only a span short of its floor, in the heading's
    /// words for the spans.
    public static func said(recent: SoFar, before: SoFar, counting things: String) -> String {
        let lastSeven = things == "days" ? "the last 7" : "the last 7 days"
        let recentShort = "\(recent.count) of \(recent.needed) \(things) in \(lastSeven)"
        switch (recent.isEnough, before.isEnough) {
        case (false, false):
            return "\(recentShort) and \(before.count) of \(before.needed) in the 30 before, so far"
        case (false, true): return "\(recentShort), so far"
        default:
            return "\(before.count) of \(before.needed) \(things) in the 30 days before, so far"
        }
    }

    /// "5 sessions in the last 7 days and 9 in the 30 before", or for
    /// days, "5 days in the last 7 and 9 in the 30 before": what a
    /// verdict is from, in the heading's words for the spans.
    public static func from(recent: Int, before: Int, counting things: String) -> String {
        let lastSeven = things == "days" ? "the last 7" : "the last 7 days"
        return "\(recent) \(things) in \(lastSeven) and \(before) in the 30 before"
    }

    /// Whether the verdict is About the same though its figures differ
    /// to the percent: a gap within the person's usual ups and downs,
    /// which "About the same" beside 60% against 78% has to say.
    public var isWithinUsualThoughDifferent: Bool {
        guard case .verdict(.aboutTheSame, let recent, let before) = reading else { return false }
        return Self.percent(recent) != Self.percent(before)
    }

    /// "72% → 75%": a measure of shares, before then lately; nil before a
    /// verdict.
    public var sharesFigure: String? {
        guard case .verdict(_, let recent, let before) = reading else { return nil }
        return "\(Self.percent(before)) → \(Self.percent(recent))"
    }

    /// "72% → 75% clean", with "as your tempo rose" where `tempo`, best
    /// clean tempo's verdict, is Better or Clearly better: a clean share
    /// steady or lower while the tempo climbs is the method working, not
    /// a slip. Nil before a verdict.
    public func cleanSharesFigure(besideTempo tempo: Trend) -> String? {
        let rose = tempo == .better || tempo == .clearlyBetter
        return sharesFigure.map { "\($0) clean" + (rose ? " as your tempo rose" : "") }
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
        Trend.sum(values) / Double(max(values.count, 1))
    }

    private static func percent(_ share: Double) -> String {
        "\(Int((share * 100).rounded()))%"
    }
}

extension Comparison {
    /// The first day a verdict can come by the comparison's own rule, for
    /// someone who has practiced on `practiceDays` and practices each day
    /// from `today` on: the day the last 7 days hold ``Trend/floor``'s
    /// recent days of practice and the 30 before them its earlier ones.
    /// Days of practice stand for the values a measure counts: best clean
    /// tempo, chord changes and cards give one a day, the fewest any
    /// measure gives (clean reps gives one a session, cold runs one a
    /// song a day), so it's the latest a first verdict comes. The spans
    /// are whole days, so each day falls in one of them.
    public static func firstVerdictDay(
        practiceDays: [Date], today: Date, calendar: Calendar = .current
    ) -> Date {
        let today = calendar.startOfDay(for: today)
        let past = Set(
            practiceDays.compactMap {
                calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: $0)).day
            }
            .filter { $0 < 0 })
        // Every day from today on is practiced, as the forecast supposes.
        func practiced(_ days: ClosedRange<Int>) -> Int {
            days.filter { $0 >= 0 || past.contains($0) }.count
        }
        let first = (0...365).first { day in
            practiced(day - 6...day) >= Trend.floor.recent
                && practiced(day - 36...day - 7) >= Trend.floor.before
        }
        return calendar.date(byAdding: .day, value: first ?? 365, to: today) ?? today
    }
}
