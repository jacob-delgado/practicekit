import Accelerate
import Analysis
import Audio
import Library
import PracticeVocabulary
import Stretch

/// Renders one practice mix from a song's stems: sum the recipe's stems, change speed and key (with tuning
/// correction), match the loudness, and limit the true peak: with one gain for both sides, but for the split
/// mix's, each a mix of its own.
public enum MixRenderer {
    /// The true-peak ceiling: -1 dBTP as ITU-R BS.1770 measures it, the
    /// ceiling Apple, Spotify and EBU R 128 recommend for audio that will
    /// be AAC or MP3, as an encoder's own peaks rise past the mix's.
    public static let ceiling = TruePeak(-1)
    /// The largest loudness change applied, down and up, so a near-silent
    /// mix is not blown up into noise.
    static let loudnessRange = -20.0...15.0

    /// Why a mix could not be rendered.
    public enum Failure: Error, Equatable {
        /// A stem the recipe needs is missing.
        case missingStem(Stem)
    }

    /// The mix of `variant` from `stems`, which were stored scaled by
    /// `storedGain`. `tuningOffset` is how far the recording sits from A =
    /// 440 Hz;
    /// `loudness` is the level to match, or nil to leave it.
    public static func render(
        _ stems: [Stem: AudioSamples], storedGain: Decibels, variant: ExportVariant,
        tuningOffset: Semitones?, loudness: Loudness?
    ) throws -> AudioSamples {
        var mix = try sum(stems, storedGain: storedGain, recipe: variant.recipe)
        let pitch = variant.transpose.value + retuningToA440(for: tuningOffset).value
        if variant.speed != 1 || pitch != 0 {
            mix = TimeStretcher.render(mix, speed: variant.speed, transpose: Semitones(pitch))
        }
        if let loudness, let measured = Loudness.integrated(of: mix) {
            let change = (loudness.value - measured.value).clamped(to: loudnessRange)
            let factor = Float(pow(10, change / 20))
            mix = AudioSamples(
                channels: mix.channels.map { vDSP.multiply(factor, $0) }, sampleRate: mix.sampleRate
            )
        }
        return variant.recipe.isSplit
            ? Limiter.limitEachChannel(mix, ceiling: ceiling)
            : Limiter.limit(mix, ceiling: ceiling)
    }

    /// The key change that retunes a recording `offset` from A = 440 Hz
    /// to it, for the other players its mixes go to, whatever this Mac's
    /// tuner is set to (``RecordingPitch/correctionToA440``): none within
    /// what a tuner calls in tune.
    public static func retuningToA440(for offset: Semitones?) -> Semitones {
        offset.map { RecordingPitch(offset: $0).correctionToA440 } ?? Semitones(0)
    }

    private static func sum(
        _ stems: [Stem: AudioSamples], storedGain: Decibels, recipe: MixRecipe
    ) throws -> AudioSamples {
        let parts = try recipe.parts.map { part in
            guard let audio = stems[part.stem] else { throw Failure.missingStem(part.stem) }
            return (part, audio)
        }
        let frames = parts.map(\.1.frameCount).max() ?? 0
        var left = [Float](repeating: 0, count: frames)
        var right = [Float](repeating: 0, count: frames)
        for (part, audio) in parts {
            let factor = Float(pow(10, (part.gain.value - storedGain.value) / 20))
            let source = stereo(audio)
            switch part.side {
            case nil:
                add(source.left, times: factor, to: &left)
                add(source.right, times: factor, to: &right)
            case .some(let side):
                let mono = vDSP.multiply(0.5, vDSP.add(source.left, source.right))
                if side == .left {
                    add(mono, times: factor, to: &left)
                } else {
                    add(mono, times: factor, to: &right)
                }
            }
        }
        return AudioSamples(
            channels: [left, right], sampleRate: parts.first?.1.sampleRate ?? 44_100)
    }

    private static func stereo(_ audio: AudioSamples) -> (left: [Float], right: [Float]) {
        let left = audio.channels.first ?? []
        return (left, audio.channels.count > 1 ? audio.channels[1] : left)
    }

    private static func add(_ source: [Float], times factor: Float, to destination: inout [Float]) {
        for index in source.indices { destination[index] += source[index] * factor }
    }
}

extension Comparable {
    fileprivate func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
