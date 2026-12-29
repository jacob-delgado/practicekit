import Accelerate
import Analysis
import Audio
import Foundation

/// How far matching a mix's loudness raises or lowers it: to the
/// loudness asked for, unless raising it would push the peaks of a part
/// the limiter takes on its own (the whole mix, or a side of the split
/// mix) more than ``deepestCut`` past that part's ceiling; then only
/// that far, never below where it was, and the mix is left quieter. A
/// mix lowered to the loudness is lowered in full. A dynamic mix, as drums only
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

    /// A part of a mix the limiter takes on its own, and its ceiling.
    struct Part {
        /// Its channels.
        let audio: AudioSamples
        /// The true peak it is limited to.
        let ceiling: TruePeak
    }

    /// The change asked to match a mix measured at `measured` to
    /// `target`, within ``largestCut`` and ``largestRaise``.
    static func asked(from measured: Loudness, to target: Loudness) -> Decibels {
        Decibels(min(max(target.value - measured.value, largestCut.value), largestRaise.value))
    }

    /// `asked`, if it raises the mix, no further than puts any of `parts`'
    /// loud moments ``deepestCut`` past its ceiling, and never below no
    /// change; a cut as asked.
    static func capped(_ asked: Decibels, within parts: [Part]) -> Decibels {
        guard asked.value > 0 else { return asked }
        let room = parts.compactMap { part in
            loudMomentsPeak(of: part.audio).map { part.ceiling.value + deepestCut.value - $0.value }
        }
        .min()
        guard let room else { return asked }
        return Decibels(min(asked.value, max(0, room)))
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
