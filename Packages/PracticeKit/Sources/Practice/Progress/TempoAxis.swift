/// The tempo chart's axis (docs/design.md, *Progress*): from a floor near
/// the slowest point, not zero, which flattened a climb from 55 to 76, to
/// a little above the fastest, so a 1 BPM wobble near full speed can't
/// fill the plot either.
public enum TempoAxis {
    /// From the lower of the slowest of `bpms` and 80% of `fullSpeedBPM`,
    /// rounded down to 10, to the higher of full speed and the fastest,
    /// plus 5; nil with nothing to chart.
    public static func domain(bpms: [Int], fullSpeedBPM: Int?) -> ClosedRange<Int>? {
        let floorBPM = ([bpms.min()] + [fullSpeedBPM.map { $0 * 4 / 5 }]).compactMap(\.self).min()
        let top = ([bpms.max()] + [fullSpeedBPM]).compactMap(\.self).max()
        guard let floorBPM, let top else { return nil }
        return floorBPM / 10 * 10...top + 5
    }
}
