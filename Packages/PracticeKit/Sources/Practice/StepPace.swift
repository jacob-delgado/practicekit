/// How a step's time compared with its plan: a stat for Progress. A step is
/// on time within a tolerance of 15 seconds or a tenth of the plan,
/// whichever is larger; the countdown itself turns red the moment it passes
/// zero.
public enum StepPace: String, CaseIterable, Sendable {
    case early, onTime, over

    /// The pace of a step planned for `planned` seconds that took `actual`.
    public static func of(planned: Double, actual: Double) -> StepPace {
        let tolerance = max(15, planned * 0.1)
        if actual < planned - tolerance { return .early }
        if actual > planned + tolerance { return .over }
        return .onTime
    }
}
