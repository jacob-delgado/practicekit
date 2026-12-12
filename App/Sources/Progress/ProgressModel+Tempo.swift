import Journal

/// The tempo chart's questions of the model: how far the charted song
/// is past full speed, and whether a section holds it.
extension ProgressModel {
    /// How far the charted song is past `fullSpeedBPM`, its own tempo.
    func fullSpeedStage(atBPM fullSpeedBPM: Int) -> FullSpeedStage {
        FullSpeedStage(
            held: tempo.heldEver, coldRuns: tempo.coldRunsEver, fullSpeedBPM: fullSpeedBPM,
            coldRunDaysNeeded: AppSettings.rules.coldRunDaysToPass)
    }

    /// Whether `line`, a section's, held `fullSpeedBPM`, its song's own
    /// tempo, on its latest day: then it's time to play it in context.
    func holdsFullSpeed(_ line: TempoLine, fullSpeedBPM: Int) -> Bool {
        tempo.held.holdsFullSpeed(line, fullSpeedBPM: fullSpeedBPM)
    }
}
