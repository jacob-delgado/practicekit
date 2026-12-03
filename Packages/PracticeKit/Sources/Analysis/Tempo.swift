import Accelerate
import Audio
import Foundation

/// The tempo of a song in beats per minute, for the speed display and the
/// practice files' names.
///
/// Onset strength is the spectral flux of the log spectrum (how much louder
/// each frame got than the last); its autocorrelation peaks at the beat
/// period. Candidates between 40 and 240 BPM are weighted toward common
/// tempos (librosa's log-normal prior, centered on 120 BPM, one octave wide),
/// which keeps a steady pulse from reading as half or double time.
public enum Tempo {
    /// The tempo in BPM, or nil when there is no steady pulse to find.
    public static func estimate(of buffer: AudioSamples) -> Double? {
        guard
            let spectrogram = Spectrogram(
                mono: buffer.mono, sampleRate: buffer.sampleRate, fftSize: 2_048, hop: 256)
        else { return nil }
        let flux = spectralFlux(spectrogram)
        guard flux.relativeStrength >= minimumOnsetStrength else { return nil }
        let onsets = vDSP.add(-vDSP.mean(flux.values), flux.values)
        let framesPerSecond = buffer.sampleRate / Double(spectrogram.hop)
        let correlation = autocorrelation(onsets, maxLag: Int(60 * framesPerSecond / 30))
        guard let zeroLag = correlation.first, zeroLag > 0 else { return nil }
        guard let lag = bestLag(correlation, framesPerSecond: framesPerSecond),
            correlation[lag] / zeroLag >= minimumPeriodicity
        else { return nil }
        return 60 * framesPerSecond / refined(lag, correlation)
    }

    private static let slowestBPM = 40.0
    private static let fastestBPM = 240.0
    private static let priorCenterBPM = 120.0
    private static let priorWidthOctaves = 1.0
    private static let minimumPeriodicity: Float = 0.2
    /// Mean onset strength relative to the spectrum's level. Measured: a
    /// steady tone 0.007, a sustained chord 0.015, a click track 0.118. Music
    /// with any attacks (picking, drums) sits well above 0.02; below it there
    /// is no pulse, only the ripple of windowing a sustained sound.
    private static let minimumOnsetStrength: Float = 0.02

    /// Half-wave rectified flux of the log spectrum, and its mean relative to
    /// the spectrum's mean level.
    private static func spectralFlux(
        _ spectrogram: Spectrogram
    ) -> (
        values: [Float], relativeStrength: Float
    ) {
        let logFrames = spectrogram.frames.map { frame in frame.map { log1p(1_000 * $0) } }
        let flux =
            [0]
            + (1..<logFrames.count).map { index in
                zip(logFrames[index], logFrames[index - 1]).reduce(Float(0)) {
                    $0 + max(0, $1.0 - $1.1)
                }
            }
        let level = vDSP.mean(logFrames.map { vDSP.sum($0) })
        return (flux, level > 0 ? vDSP.mean(flux) / level : 0)
    }

    private static func autocorrelation(_ signal: [Float], maxLag: Int) -> [Float] {
        let lags = min(maxLag, signal.count - 1)
        guard lags > 0 else { return [] }
        return (0...lags).map { lag in
            vDSP.dot(signal[0..<signal.count - lag], signal[lag..<signal.count])
        }
    }

    /// The lag with the strongest prior-weighted correlation in tempo range.
    private static func bestLag(_ correlation: [Float], framesPerSecond: Double) -> Int? {
        let shortest = max(1, Int(60 * framesPerSecond / fastestBPM))
        let longest = min(correlation.count - 2, Int(60 * framesPerSecond / slowestBPM))
        guard shortest < longest else { return nil }
        return (shortest...longest).max { lhs, rhs in
            weighted(correlation, lhs, framesPerSecond)
                < weighted(correlation, rhs, framesPerSecond)
        }
    }

    private static func weighted(
        _ correlation: [Float], _ lag: Int, _ framesPerSecond: Double
    )
        -> Double
    {
        let bpm = 60 * framesPerSecond / Double(lag)
        let octaves = log2(bpm / priorCenterBPM) / priorWidthOctaves
        return Double(correlation[lag]) * exp(-0.5 * octaves * octaves)
    }

    /// The beat period in fractional frames. The peak four beats out is
    /// located (when the signal is long enough) and divided by four, which
    /// quarters the error of a single frame-quantized peak.
    private static func refined(_ lag: Int, _ correlation: [Float]) -> Double {
        for multiple in [4, 2] where multiple * lag + 2 < correlation.count {
            let range = (multiple * lag - multiple)...(multiple * lag + multiple)
            if let peak = range.max(by: { correlation[$0] < correlation[$1] }) {
                return (Double(peak) + parabolicOffset(at: peak, correlation)) / Double(multiple)
            }
        }
        return Double(lag) + parabolicOffset(at: lag, correlation)
    }

    private static func parabolicOffset(at index: Int, _ values: [Float]) -> Double {
        let (left, center, right) = (
            Double(values[index - 1]), Double(values[index]), Double(values[index + 1])
        )
        let curvature = left - 2 * center + right
        return curvature == 0 ? 0 : 0.5 * (left - right) / curvature
    }
}
