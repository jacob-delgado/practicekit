import Accelerate
import Analysis
import Audio
import Library
import PracticeVocabulary
import Stretch

/// Renders one practice mix from a song's stems: sum the recipe's stems, change speed and key (with tuning
/// correction), match the loudness, and limit the true peak: with one gain for both sides, but for the split
/// mix's, each a mix of its own, with a ceiling of its own.
public enum MixRenderer {
    /// The usual true-peak ceiling: -1 dBTP as ITU-R BS.1770 measures it,
    /// the ceiling Apple and EBU R 128 recommend for audio that will be
    /// AAC or MP3, as an encoder's own peaks rise past the mix's, and
    /// Spotify for a master no louder than -14 LUFS (``loudCeiling`` is
    /// for one louder).
    static let usualCeiling = TruePeak(-1)
    /// The ceiling for a mix louder than ``loudMix``: -2 dBTP, as Spotify
    /// asks of a master louder than -14 LUFS, because lossy encoding
    /// overshoots more on dense, loud audio. Every format takes it, as a
    /// lossless mix is often made AAC later, by syncing it to an iPhone.
    static let loudCeiling = TruePeak(-2)
    /// The loudness asked of a mix, matched, or its own, left as it is,
    /// past which it is limited to ``loudCeiling``: Spotify's measure of
    /// a master dense and loud enough to overshoot. The app matches no
    /// mix louder, so only a mix left at its own level, or a side of the
    /// split mix, measured on its own, reaches it.
    static let loudMix = Loudness(-14)

    /// Why a mix could not be rendered.
    public enum Failure: Error, Equatable {
        /// A stem the recipe needs is missing.
        case missingStem(Stem)
    }

    /// The mix of `variant` from `stems`, which were stored scaled by
    /// `storedGain`. `tuningOffset` is how far the recording sits from A =
    /// 440 Hz;
    /// `loudness` is the level to match, or nil to leave it; a dynamic mix
    /// is matched only so far (``LoudnessMatch``).
    public static func render(
        _ stems: [Stem: AudioSamples], storedGain: Decibels, variant: ExportVariant,
        tuningOffset: Semitones?, loudness: Loudness?
    ) throws -> AudioSamples {
        var mix = try sum(stems, storedGain: storedGain, recipe: variant.recipe)
        let pitch = variant.transpose.value + retuningToA440(for: tuningOffset).value
        if variant.speed != 1 || pitch != 0 {
            mix = TimeStretcher.render(mix, speed: variant.speed, transpose: Semitones(pitch))
        }
        let level = Loudness.integrated(of: mix)
        // Nil for a mix left at its own level, or one too short or quiet
        // to measure.
        let asked = level.flatMap { measured in
            loudness.map { LoudnessMatch.asked(from: measured, to: $0) }
        }
        // The programs the limiter takes on its own: the whole mix, with
        // one gain for both sides so its stereo image holds, or each side
        // of the split mix. Each takes its ceiling from the loudness asked
        // of it, for how far it is raised and for the limiter alike, so
        // they agree where its hits leave it short of that loudness.
        let eachProgram = variant.recipe.isSplit ? sides(of: mix) : [(mix, level)]
        let programs = eachProgram.map { audio, own in
            LoudnessMatch.Program(
                audio: audio,
                ceiling: ceiling(forMixAt: own.map { Loudness($0.value + (asked?.value ?? 0)) }))
        }
        let change = asked.map { LoudnessMatch.capped($0, within: programs) } ?? Decibels(0)
        return AudioSamples(
            channels: programs.flatMap { limited($0, raisedBy: change) }, sampleRate: mix.sampleRate
        )
    }

    /// Each side of the split mix, a mix of its own, and its loudness as
    /// it would measure in both speakers, as no guitar measures the band.
    private static func sides(of mix: AudioSamples) -> [(AudioSamples, Loudness?)] {
        mix.channels.map { side in
            let both = AudioSamples(channels: [side, side], sampleRate: mix.sampleRate)
            return (
                AudioSamples(channels: [side], sampleRate: mix.sampleRate),
                Loudness.integrated(of: both)
            )
        }
    }

    /// The channels of `program` raised by `change`, then limited to its
    /// ceiling.
    private static func limited(
        _ program: LoudnessMatch.Program, raisedBy change: Decibels
    )
        -> [[Float]]
    {
        Limiter.limit(raised(program.audio, by: change), ceiling: program.ceiling).channels
    }

    /// `audio` raised by `change`: as it is, uncopied, for none, as every
    /// mix not made equally loud is.
    private static func raised(_ audio: AudioSamples, by change: Decibels) -> AudioSamples {
        guard change.value != 0 else { return audio }
        let factor = Float(pow(10, change.value / 20))
        return AudioSamples(
            channels: audio.channels.map { vDSP.multiply(factor, $0) },
            sampleRate: audio.sampleRate)
    }

    /// The ceiling for a mix asked to be at `loudness`, or too short or
    /// quiet to measure.
    private static func ceiling(forMixAt loudness: Loudness?) -> TruePeak {
        guard let loudness, loudness.value > loudMix.value else { return usualCeiling }
        return loudCeiling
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
