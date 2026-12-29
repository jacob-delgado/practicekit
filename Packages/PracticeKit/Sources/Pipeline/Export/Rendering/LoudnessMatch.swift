import Analysis
import Audio

/// How far matching a mix's loudness raises or lowers it: to the
/// loudness asked for, unless that would push its peaks more than
/// ``deepestCut`` past the ceiling it is limited to; then only that far,
/// and the mix is left a little quieter. A dynamic mix, as drums only
/// from a lightly compressed record, keeps the snap of its hits, where
/// the limiter would otherwise take as much off each as it stands over
/// the ceiling, and still leave the mix short of the loudness.
enum LoudnessMatch {
    /// As much as a mastering engineer's look-ahead limiter takes off a
    /// drum bus's hits while they keep their shape.
    static let deepestCut = Decibels(3)
    /// The largest change, down and up, so a near-silent mix is not blown
    /// up into noise.
    static let range = -20.0...15.0

    /// The change, in decibels, that matches `mix`, measured at
    /// `measured`, to `target`, before a limiter at `ceiling`.
    static func change(
        of mix: AudioSamples, measured: Loudness, to target: Loudness, ceiling: TruePeak
    ) -> Double {
        var change = target.value - measured.value
        if let peak = TruePeak(of: mix) {
            change = min(change, ceiling.value + deepestCut.value - peak.value)
        }
        return min(max(change, range.lowerBound), range.upperBound)
    }
}
