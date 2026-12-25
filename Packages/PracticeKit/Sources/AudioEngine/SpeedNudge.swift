import PracticeVocabulary

/// A press of Slower or Faster: the Playback menu's, its keys', or a
/// pedal's.
public enum SpeedNudge: Sendable {
    /// Slower, the minus key.
    case slower
    /// Faster, the equals key.
    case faster
}

extension SongSettings {
    /// The speed one press of `nudge` leaves the song at. With its tempo
    /// known, the stops are whole tempos `stepBPM` apart counted from full
    /// speed, the practice method's step, so a press reaches the next
    /// tempo goal and full speed is always one of them; a speed between
    /// stops moves to the nearest one that way. Without a tempo, a press
    /// moves a twentieth of full speed. Never past ``speedRange``.
    public static func speed(
        _ speed: Double, nudged nudge: SpeedNudge, stepBPM: Int, fullSpeedBPM: Int?
    ) -> Double {
        let nudged: Double
        if let fullSpeedBPM, fullSpeedBPM > 0, stepBPM > 0 {
            let full = Double(fullSpeedBPM)
            let stops = (speed * full - full) / Double(stepBPM)
            let stop = stops.rounded()
            let onAStop = abs(stops - stop) < 1e-6
            let next =
                switch nudge {
                case .slower: onAStop ? stop - 1 : stops.rounded(.down)
                case .faster: onAStop ? stop + 1 : stops.rounded(.up)
                }
            nudged = (full + next * Double(stepBPM)) / full
        } else {
            nudged = speed + (nudge == .slower ? -0.05 : 0.05)
        }
        return min(max(nudged, speedRange.lowerBound), speedRange.upperBound)
    }

    /// The whole tempos the speed slider stops at for a song at
    /// `fullSpeedBPM`: those ``speedRange`` holds, full speed among them.
    public static func tempoRange(fullSpeedBPM: Int) -> ClosedRange<Int> {
        let full = Double(fullSpeedBPM)
        let slowest = Int((full * speedRange.lowerBound).rounded(.up))
        return slowest...max(slowest, Int((full * speedRange.upperBound).rounded(.down)))
    }
}
