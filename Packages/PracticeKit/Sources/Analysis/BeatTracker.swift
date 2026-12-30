import Accelerate
import Audio
import Foundation

/// Where a song's beats fall, in seconds from its start, and how strongly
/// each is struck.
public struct BeatGrid: Equatable, Sendable {
    /// Each beat's time, in order.
    public let beats: [Double]
    /// Each beat's onset strength, in step with ``beats``: how sharply the
    /// sound rises there, in standard deviations of the song's rises, so a
    /// downbeat or backbeat the band leans on stands above an offbeat.
    public let strengths: [Double]

    /// The song's pulse: the median gap between one beat and the next, so
    /// beats found at another pace, in an intro in free time or a
    /// breakdown, don't move it as they would an average. Each beat falls
    /// on an analysis frame, though, so a single gap is a frame out, 2 BPM
    /// at 180: the gaps within ``pulseLeeway`` of the median are averaged.
    public var tempoBPM: Double? {
        let gaps = zip(beats.dropFirst(), beats).map { $0 - $1 }.sorted()
        guard !gaps.isEmpty else { return nil }
        let median = gaps[gaps.count / 2]
        let pulse = gaps.filter { abs($0 - median) <= median * Self.pulseLeeway }
        let period = pulse.reduce(0, +) / Double(pulse.count)
        guard period > 0 else { return nil }
        return 60 / period
    }

    /// How far a gap may be from the median and still be the pulse: past
    /// a frame either side at the fastest tempo, short of another pace.
    static let pulseLeeway = 0.05
}

/// Finds the beats of a song by dynamic programming (Ellis, 2007): of all
/// sequences of beats, the one that best lines up with the onsets while
/// keeping close to the tempo. It follows a band that speeds up or slows
/// down, which a fixed grid would not.
public enum BeatTracker {
    /// How strongly beats keep to the tempo; librosa's default.
    static let tightness = 100.0

    /// The beats of `audio`, or nil when it has no steady pulse.
    public static func track(_ audio: AudioSamples) -> BeatGrid? {
        guard let tempo = Tempo.estimate(of: audio),
            let spectrogram = Spectrogram(
                mono: audio.mono, sampleRate: audio.sampleRate, fftSize: 2_048, hop: 256)
        else { return nil }
        let framesPerSecond = audio.sampleRate / Double(spectrogram.hop)
        let flux = Tempo.spectralFlux(spectrogram).values
        let spread = max(standardDeviation(flux), 1e-6)
        let onsets = flux.map { Double($0) / Double(spread) }
        let period = 60 * framesPerSecond / tempo
        let beats = bestBeats(onsets: onsets, period: period)
        // A frame's flux rises when its window's end reaches the onset, so the
        // onset sits about a window length after the frame starts.
        let lead = Double(spectrogram.fftSize) - Double(spectrogram.hop) / 2
        return BeatGrid(
            beats: beats.map { (Double($0 * spectrogram.hop) + lead) / audio.sampleRate },
            strengths: beats.map { onsets[$0] })
    }

    /// The highest-scoring beat frames: each beat adds its onset strength
    /// and pays for any gap from the one before that differs from `period`.
    static func bestBeats(onsets: [Double], period: Double) -> [Int] {
        let count = onsets.count
        guard count > 0, period > 1 else { return [] }
        var score = onsets
        var previous = [Int](repeating: -1, count: count)
        let shortest = Int((period / 2).rounded())
        let longest = Int((period * 2).rounded())
        for frame in 0..<count {
            let earliest = max(0, frame - longest)
            let latest = frame - shortest
            guard latest >= earliest else { continue }
            var best = -Double.infinity
            var bestFrame = -1
            for candidate in earliest...latest {
                let ratio = log(Double(frame - candidate) / period)
                let value = score[candidate] - tightness * ratio * ratio
                if value > best {
                    best = value
                    bestFrame = candidate
                }
            }
            if best > 0 {
                score[frame] += best
                previous[frame] = bestFrame
            }
        }
        // End on the best-scoring frame in the last beat period.
        let tail = max(0, count - Int(period.rounded()))
        guard var frame = (tail..<count).max(by: { score[$0] < score[$1] }) else { return [] }
        var beats = [frame]
        while previous[frame] >= 0 {
            frame = previous[frame]
            beats.append(frame)
        }
        return beats.reversed()
    }

    private static func standardDeviation(_ values: [Float]) -> Float {
        let mean = vDSP.mean(values)
        return sqrt(vDSP.mean(vDSP.square(vDSP.add(-mean, values))))
    }
}
