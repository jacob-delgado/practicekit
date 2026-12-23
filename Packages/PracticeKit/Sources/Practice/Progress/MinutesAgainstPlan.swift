/// Minutes practiced against minutes planned, as Progress's minutes chart
/// and the journal say them (docs/design.md, *Progress* and *Journal*).
public enum MinutesAgainstPlan {
    /// "12 of 15 min planned" up to the plan; past it "40 min, 25
    /// planned", as "40 of 25" read as forty out of twenty-five; and
    /// "12 min, none planned" with none.
    public static func words(practiced: Int, planned: Int) -> String {
        guard planned > 0 else { return "\(practiced) min, none planned" }
        guard practiced > planned else { return "\(practiced) of \(planned) min planned" }
        return "\(practiced) min, \(planned) planned"
    }
}
