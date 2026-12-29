import Accelerate
import Analysis
import Audio
import Foundation

/// How far matching a mix's loudness raises or lowers it: to the
/// loudness asked for, unless that would leave the peaks of a program
/// the limiter takes on its own (the whole mix, or a side of the split
/// mix) more than ``deepestCut`` past that program's ceiling; then only
/// so far, and the mix is left quieter, at one loudness wherever it
/// starts, from under the loudness as from over it. A dynamic mix, as drums only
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
    /// The share of a mix's stretches that sound its loudest moments, set
    /// aside, may take: a count-in, a rimshot, a few hotter hits or a
    /// separation's artifact, which the limiter takes instead. A share,
    /// not a count, so a slower copy of a mix, longer, is matched as the
    /// mix is; 1%, as 0.1% left a count-in of four clicks holding a
    /// three-minute song down by as much as they stood over its hits.
    private static let setAside = 0.01
    /// The quietest a stretch's true peak is and still sounds, counted in
    /// the share: -70 dBFS, as BS.1770 gates silence out of loudness, so
    /// a stem that plays a fill in a long song isn't matched as though
    /// its silence were loud moments' room, every hit set aside.
    private static let soundingPeak = Float(pow(10, -70.0 / 20))

    /// A program the limiter takes on its own, the whole mix or a side of
    /// the split mix, and its ceiling.
    struct Program {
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

    /// `asked`, or less, so no program's loud moments end more than
    /// ``deepestCut`` past its ceiling, within ``largestCut``: one bound
    /// whichever way the mix is asked to move, so where it lands moves
    /// smoothly with its own level, never a step apart either side of
    /// the loudness asked.
    static func capped(_ asked: Decibels, within programs: [Program]) -> Decibels {
        let room = programs.compactMap { program in
            loudMomentsPeak(of: program.audio).map {
                program.ceiling.value + deepestCut.value - $0.value
            }
        }
        .min()
        guard let room else { return asked }
        return Decibels(max(largestCut.value, min(asked.value, room)))
    }

    /// The true peak `audio`'s loud moments reach: its 100 ms stretches'
    /// true peaks, one moment to a stretch louder than its neighbors, so
    /// a hit across the line between two is one moment, its loudest set
    /// aside, as many as 1% of its stretches that sound and at least
    /// one, read between the moments either side of that many, so the
    /// peak moves smoothly as a mix grows longer; nil for silence. The
    /// limiter meters the same peaks again, times the gain: it takes
    /// audio alone, and handing it these would take a frame-length array
    /// beside the audio, to save one pass.
    private static func loudMomentsPeak(of audio: AudioSamples) -> TruePeak? {
        let stretches = stretchPeaks(of: audio)
        let moments = loudestMomentsFirst(of: stretches)
        guard let loudest = moments.first, loudest > 0 else { return nil }
        let rank = max(1, setAside * Double(stretches.count { $0 > soundingPeak }))
        let below = min(Int(rank), moments.count - 1)
        let above = min(below + 1, moments.count - 1)
        let between = rank - rank.rounded(.down)
        return TruePeak(
            (1 - between) * decibels(moments[below]) + between * decibels(moments[above]))
    }

    /// The true peak of each 100 ms stretch of `audio`.
    private static func stretchPeaks(of audio: AudioSamples) -> [Float] {
        let framePeaks = TruePeak.framePeaks(of: audio)
        let stretch = max(1, Int((stretchSeconds * audio.sampleRate).rounded()))
        return stride(from: 0, to: framePeaks.count, by: stretch).map { start in
            vDSP.maximum(framePeaks[start..<min(framePeaks.count, start + stretch)])
        }
    }

    /// The moments of `stretches`, loudest first: each stretch but those
    /// beside a louder one taken first, as a hit's peaks reach a little
    /// way into the stretch before it, and a hit across the line between
    /// two fills both.
    private static func loudestMomentsFirst(of stretches: [Float]) -> [Float] {
        var beside = [Bool](repeating: false, count: stretches.count)
        var moments: [Float] = []
        for index in stretches.indices.sorted(by: { stretches[$0] > stretches[$1] })
        where !beside[index] {
            moments.append(stretches[index])
            for neighbor in max(0, index - 1)...min(stretches.count - 1, index + 1) {
                beside[neighbor] = true
            }
        }
        return moments
    }

    /// `peak` in decibels, silence as far down as any meter reads.
    private static func decibels(_ peak: Float) -> Double {
        20 * log10(max(Double(peak), 1e-10))
    }
}
