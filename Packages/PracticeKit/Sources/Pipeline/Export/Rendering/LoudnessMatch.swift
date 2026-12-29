import Accelerate
import Analysis
import Audio
import Foundation

/// How far matching a mix's loudness raises or lowers it: to the
/// loudness asked for, unless raising it would push its peaks more than
/// ``deepestCut`` past the ceiling it is limited to; then only that far,
/// never below where it was, and the mix is left quieter. A mix lowered
/// to the loudness is lowered in full. A dynamic mix, as drums only
/// from a lightly compressed record, keeps the snap of its hits, where
/// the limiter would otherwise take as much off each as it stands over
/// the ceiling, and still leave the mix short of the loudness. Its peaks
/// are those its loud moments reach (``loudMomentsPeak(of:)``), so one
/// stray click doesn't hold the whole mix down.
enum LoudnessMatch {
    /// As much as a mastering engineer's look-ahead limiter takes off a
    /// drum bus's hits while they keep their shape.
    static let deepestCut = Decibels(3)
    /// The most matching turns a mix down.
    static let largestCut = Decibels(-20)
    /// The most matching turns a mix up, so a near-silent mix is not
    /// blown up into noise.
    static let largestRaise = Decibels(15)
    /// The stretches a mix's loud moments are measured over.
    private static let stretchSeconds = 0.1
    /// The share of a mix's stretches, its loudest, that its loud moments
    /// are measured without: a rimshot, a count-in's click or a
    /// separation's artifact, which the limiter takes instead.
    private static let setAside = 0.001

    /// The change that matches `mix`, measured at `measured`, to
    /// `target`, before a limiter at `ceiling`.
    static func change(
        of mix: AudioSamples, measured: Loudness, to target: Loudness, ceiling: TruePeak
    ) -> Decibels {
        var change = target.value - measured.value
        if change > 0, let peak = loudMomentsPeak(of: mix) {
            change = min(change, max(0, ceiling.value + deepestCut.value - peak.value))
        }
        return Decibels(min(max(change, largestCut.value), largestRaise.value))
    }

    /// The true peak `mix`'s loud moments reach: the loudest of its 100 ms
    /// stretches' true peaks once its loudest 0.1% of them, at least one,
    /// are set aside; nil for silence.
    private static func loudMomentsPeak(of mix: AudioSamples) -> TruePeak? {
        let framePeaks = TruePeak.framePeaks(of: mix)
        let stretch = max(1, Int((stretchSeconds * mix.sampleRate).rounded()))
        let loudestFirst = stride(from: 0, to: framePeaks.count, by: stretch).map { start in
            vDSP.maximum(framePeaks[start..<min(framePeaks.count, start + stretch)])
        }
        .sorted(by: >)
        guard !loudestFirst.isEmpty else { return nil }
        let setAsideCount = Int((Double(loudestFirst.count) * setAside).rounded(.up))
        let peak = loudestFirst[min(setAsideCount, loudestFirst.count - 1)]
        return peak > 0 ? TruePeak(20 * log10(Double(peak))) : nil
    }
}
