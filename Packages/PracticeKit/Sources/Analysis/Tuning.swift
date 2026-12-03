import Foundation
import Library

/// How far a recording sits from standard pitch (A440), so a guitar tuned
/// with a tuner can be made to sound right with it.
///
/// The method is librosa's `estimate_tuning`, which the Python script used:
/// take the strong spectral peaks of every frame, measure each one's offset
/// from the nearest equal-tempered semitone, and take the most common offset.
/// Every note of a slightly sharp recording is sharp by the same amount, so
/// the offsets pile up at one value whatever the music is.
public enum Tuning {
    /// The offset from A440 in semitones, -0.5...0.5 (positive is sharp), or
    /// nil when the audio has too few clear pitches to tell.
    public static func offset(of buffer: AudioBuffer) -> Semitones? {
        guard
            let spectrogram = Spectrogram(
                mono: buffer.mono, sampleRate: buffer.sampleRate, fftSize: 8_192, hop: 4_096)
        else { return nil }
        let residuals = spectrogram.frames.flatMap { peakResiduals(in: $0, of: spectrogram) }
        guard residuals.count >= minimumPeaks else { return nil }
        return Semitones(mostCommon(residuals))
    }

    private static let lowestHz = 80.0
    private static let highestHz = 4_000.0
    private static let peakThreshold: Float = 0.1
    private static let minimumPeaks = 20
    private static let histogramBins = 100

    /// Each strong peak's distance from the nearest semitone, in semitones.
    private static func peakResiduals(in frame: [Float], of spectrogram: Spectrogram) -> [Double] {
        let low = max(1, spectrogram.bin(ofFrequency: lowestHz))
        let high = min(frame.count - 2, spectrogram.bin(ofFrequency: highestHz))
        guard let loudest = frame[low...high].max(), loudest > 1e-4, low < high else { return [] }
        let threshold = loudest * peakThreshold
        return (low...high).compactMap { bin -> Double? in
            let value = frame[bin]
            guard value > threshold, value > frame[bin - 1], value >= frame[bin + 1] else {
                return nil
            }
            let frequency = spectrogram.frequency(ofBin: Double(bin) + offset(at: bin, in: frame))
            let semitones = 12 * log2(frequency / 440)
            return semitones - semitones.rounded()
        }
    }

    /// The peak's position between bins, from a parabola through the log
    /// magnitudes of the bin and its neighbors.
    private static func offset(at bin: Int, in frame: [Float]) -> Double {
        let (left, center, right) = (
            log(Double(frame[bin - 1])), log(Double(frame[bin])), log(Double(frame[bin + 1]))
        )
        let curvature = left - 2 * center + right
        return curvature == 0 ? 0 : 0.5 * (left - right) / curvature
    }

    /// The center of the fullest one-cent histogram bin, refined to the mean
    /// of the offsets near it.
    private static func mostCommon(_ residuals: [Double]) -> Double {
        var counts = [Int](repeating: 0, count: histogramBins)
        for residual in residuals {
            let index = Int((residual + 0.5) * Double(histogramBins))
            counts[min(max(index, 0), histogramBins - 1)] += 1
        }
        let fullest = counts.indices.max { counts[$0] < counts[$1] } ?? histogramBins / 2
        let center = (Double(fullest) + 0.5) / Double(histogramBins) - 0.5
        let near = residuals.filter { abs($0 - center) <= 0.03 }
        return near.isEmpty ? center : near.reduce(0, +) / Double(near.count)
    }
}
