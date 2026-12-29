import Accelerate
import Analysis
import Audio
import Foundation

/// A true-peak limiter for exported mixes. It brings a mix's true peak to
/// at or under a ceiling, as ITU-R BS.1770 measures it (``TruePeak``):
/// between samples as well as at them. Audio away from any peak over the
/// ceiling plays as it was, however close under it.
///
/// Before a peak, the gain comes down over 5 ms, in a straight line in
/// decibels, to the deepest cut any peak in the next 5 ms needs, so it is
/// down by the time the peak arrives, at any depth. From the last peak,
/// the cut decays in decibels with a time constant of 100 ms, held a
/// little above a pure decay, 2.5% of the cut at most, for the first
/// 5 ms while the look-ahead lets go of the peak: by half in 72 ms, and
/// to within a tenth of a decibel in under half a second from a cut as
/// deep as 12 dB. Within a bass note's cycle, 32.4 ms at most (a
/// five-string bass's low B), the gain hardly moves, so the note is
/// turned down, not reshaped.
public enum Limiter {
    /// How long the gain takes to come down before a peak, and how far
    /// ahead it looks for the deepest cut it needs.
    static let attackSeconds = 0.005
    /// The time constant of the recovery after a peak, in decibels: the
    /// shortest of 50, 75 and 100 ms that keeps every bass note, down to
    /// a five-string bass's low B (31 Hz), clearly under 1% distortion
    /// however deep the cut, 0.70% at most; 75 ms reaches 0.89%, and
    /// 50 ms 1.23%. A longer release leaves a heavily limited mix
    /// quieter: 150 ms takes another 0.15 dB off a loud drum loop.
    static let releaseSeconds = 0.1
    /// How far under the ceiling the gain aims, so a point rebuilt from
    /// frames whose gains differ a little still lands under it.
    private static let margin = Decibels(-0.03)

    /// `audio` with its true peak brought to at or under `ceiling`, and
    /// the audio away from its peaks as it was. Every channel takes the
    /// same gain, so a stereo image holds.
    public static func limit(_ audio: AudioSamples, ceiling: TruePeak) -> AudioSamples {
        evenlyLowered(shaped(audio, under: ceiling), under: ceiling)
    }

    /// `audio` with each channel limited on its own, as ``limit(_:ceiling:)``
    /// limits a whole mix: for channels that are mixes of their own, as the
    /// split mix's guitar and band are, so one's peaks never turn the other
    /// down.
    public static func limitEachChannel(_ audio: AudioSamples, ceiling: TruePeak) -> AudioSamples {
        let rate = audio.sampleRate
        let alone = audio.channels.map { AudioSamples(channels: [$0], sampleRate: rate) }
        return AudioSamples(
            channels: alone.flatMap { limit($0, ceiling: ceiling).channels }, sampleRate: rate)
    }

    /// `audio` lowered evenly, if its true peak is over `ceiling`, to the
    /// margin under it, and as it was if not. Scaling every frame alike
    /// scales every point rebuilt between them alike, so it lands under
    /// the ceiling whatever the audio, the margin covering float rounding.
    ///
    /// No audio is known to reach it. Of 1,960 signals made to beat the
    /// shaped gain (clipped masters, square waves, noise bursts, clicks
    /// on clicks), the loudest it left was -1.0217 dBTP; only a click
    /// about 200 dB over, in a passage searched out against the envelope,
    /// is left over the ceiling, by 0.0001 dB. It stays so the ceiling
    /// holds by arithmetic, not by what has been measured of the envelope.
    /// That ``limit(_:ceiling:)`` calls it is untested on purpose: audio
    /// that reaches it would test the envelope's rounding, and would stop
    /// reaching it, unnoticed, at the envelope's next change.
    package static func evenlyLowered(
        _ audio: AudioSamples, under ceiling: TruePeak
    )
        -> AudioSamples
    {
        let level = Level(ceiling)
        let loudest = TruePeak.loudest(of: audio)
        guard loudest > level.limit else { return audio }
        let gain = level.aim / loudest
        return AudioSamples(
            channels: audio.channels.map { vDSP.multiply(gain, $0) },
            sampleRate: audio.sampleRate)
    }

    /// `audio` with the gain the envelope gives each frame: lowered around
    /// each peak over `ceiling`, and as it was elsewhere.
    private static func shaped(_ audio: AudioSamples, under ceiling: TruePeak) -> AudioSamples {
        var gains = TruePeak.framePeaks(of: audio)
        Envelope(sampleRate: audio.sampleRate, level: Level(ceiling)).turn(peaksIntoGains: &gains)
        guard gains.contains(where: { $0 < 1 }) else { return audio }
        return AudioSamples(
            channels: audio.channels.map { vDSP.multiply($0, gains) },
            sampleRate: audio.sampleRate)
    }

    /// The ceiling as linear amplitudes (1 at full scale).
    private struct Level {
        /// The ceiling, one float step down, so rounding cannot land a
        /// peak above it.
        let limit: Float
        /// Where the gain brings a peak over the limit: the margin under it.
        let aim: Float

        init(_ ceiling: TruePeak) {
            limit = Float(pow(10, ceiling.value / 20)).nextDown
            aim = limit * Float(pow(10, margin.value / 20))
        }
    }

    /// Turns each frame's true peak into the gain the limiter gives it.
    ///
    /// A frame whose peak is over the limit needs a cut, in decibels, that
    /// brings it to the aim. Each frame holds the deepest cut any frame in
    /// the next `window` needs; the average of the held cuts over the last
    /// `window` frames comes down in a straight line over that time,
    /// reaches each frame's cut by that frame, and never falls short of
    /// it. After, the cut decays toward that average with the release's
    /// time constant, never below it.
    private struct Envelope {
        private let window: Int
        /// How much of the cut is left after one frame of recovery.
        private let recovery: Float
        private let limit: Float
        private let aimDecibels: Float

        init(sampleRate: Double, level: Level) {
            window = max(1, Int((attackSeconds * sampleRate).rounded()))
            recovery = Float(exp(-1 / (releaseSeconds * sampleRate)))
            limit = level.limit
            aimDecibels = 20 * log10(level.aim)
        }

        func turn(peaksIntoGains values: inout [Float]) {
            var ahead = SlidingMaximum(capacity: window)
            var held = RecentMean(count: window)
            // Frames before the audio look ahead into its start too, so a
            // peak in its first moments is met in time.
            for frame in 0..<(window - 1) {
                if frame < values.count { ahead.push(cut(for: values[frame]), at: frame) }
                held.add(ahead.largest)
            }
            var cut: Float = 0
            for frame in values.indices {
                // Each value ahead is read before its frame is written.
                ahead.drop(before: frame)
                let reached = frame + window - 1
                if reached < values.count {
                    ahead.push(self.cut(for: values[reached]), at: reached)
                }
                held.add(ahead.largest)
                let average = held.mean
                cut = average >= cut ? average : average + recovery * (cut - average)
                values[frame] = cut > 0 ? Float(pow(10, -Double(cut) / 20)) : 1
            }
        }

        /// The cut, in decibels, that brings `peak` to the aim; none for a
        /// peak at or under the limit.
        private func cut(for peak: Float) -> Float {
            peak > limit ? 20 * log10(peak) - aimDecibels : 0
        }
    }

    /// The largest of the values pushed at the last few indices: a queue
    /// of only those that could still be the largest, oldest first, each
    /// larger than every one after it.
    private struct SlidingMaximum {
        private let capacity: Int
        private var indices: [Int]
        private var values: [Float]
        private var first = 0
        private var held = 0

        init(capacity: Int) {
            self.capacity = capacity
            indices = [Int](repeating: 0, count: capacity)
            values = [Float](repeating: 0, count: capacity)
        }

        /// The largest value held; 0 when none is.
        var largest: Float { held > 0 ? values[first] : 0 }

        /// Lets go of the values pushed at indices before `index`.
        mutating func drop(before index: Int) {
            while held > 0, indices[first] < index {
                first = (first + 1) % capacity
                held -= 1
            }
        }

        /// Holds `value`, pushed at `index`: the values before it that are
        /// no larger can never be the largest again.
        mutating func push(_ value: Float, at index: Int) {
            while held > 0, values[(first + held - 1) % capacity] <= value {
                held -= 1
            }
            let slot = (first + held) % capacity
            indices[slot] = index
            values[slot] = value
            held += 1
        }
    }

    /// The mean of the last `count` values added, 0 for those not yet.
    private struct RecentMean {
        private var recent: [Float]
        private var next = 0
        private var sum = 0.0

        init(count: Int) {
            recent = [Float](repeating: 0, count: count)
        }

        var mean: Float { Float(sum / Double(recent.count)) }

        mutating func add(_ value: Float) {
            sum += Double(value) - Double(recent[next])
            recent[next] = value
            next = (next + 1) % recent.count
        }
    }
}
