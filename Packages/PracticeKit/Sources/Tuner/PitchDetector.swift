import Accelerate

/// Finds the pitch of one note (a plucked string) with YIN (de Cheveigné and
/// Kawahara, 2002): the lag at which the signal best matches itself is its
/// period. Robust to a fundamental weaker than its overtones, which a low
/// guitar string often has.
public enum PitchDetector {
    /// The lowest pitch looked for: below a drop-D string's 73 Hz.
    public static let lowestHertz = 60.0
    /// The highest: above the 12th fret of the high E string.
    public static let highestHertz = 1_400.0
    /// How unlike itself the signal may be at its period and still count
    /// as a clear pitch (YIN's threshold).
    static let threshold: Float = 0.12

    /// The frequency of `samples` and how clear it is (0 to 1), or nil for
    /// silence, noise or a block too short to hold two periods.
    public static func pitch(
        of samples: [Float], sampleRate: Double
    ) -> (hertz: Double, clarity: Double)? {
        let maxLag = Int(sampleRate / lowestHertz)
        let minLag = Int(sampleRate / highestHertz)
        let window = samples.count - maxLag
        guard window > maxLag / 2, vDSP.rootMeanSquare(samples) > 0.003 else { return nil }
        let difference = differences(samples, window: window, maxLag: maxLag)
        let normalized = cumulativeMeanNormalized(difference)
        guard let lag = firstDip(normalized, from: minLag) else { return nil }
        let refined = interpolate(normalized, at: lag)
        return (sampleRate / refined, Double(1 - normalized[lag]))
    }

    /// d(τ): the squared difference between the signal and itself τ later.
    private static func differences(_ samples: [Float], window: Int, maxLag: Int) -> [Float] {
        var result = [Float](repeating: 0, count: maxLag + 1)
        samples.withUnsafeBufferPointer { all in
            guard let base = all.baseAddress else { return }
            for lag in 1...maxLag {
                var distance: Float = 0
                vDSP_distancesq(base, 1, base + lag, 1, &distance, vDSP_Length(window))
                result[lag] = distance
            }
        }
        return result
    }

    /// d'(τ): each difference over the mean of those before it, so the first
    /// lags are not mistaken for the period.
    private static func cumulativeMeanNormalized(_ difference: [Float]) -> [Float] {
        var result = [Float](repeating: 1, count: difference.count)
        var sum: Float = 0
        for lag in 1..<difference.count {
            sum += difference[lag]
            result[lag] = sum > 0 ? difference[lag] * Float(lag) / sum : 1
        }
        return result
    }

    /// The first lag under the threshold, followed down to its minimum.
    private static func firstDip(_ normalized: [Float], from minLag: Int) -> Int? {
        var lag = max(2, minLag)
        while lag < normalized.count - 1 {
            if normalized[lag] < threshold {
                while lag + 1 < normalized.count - 1, normalized[lag + 1] < normalized[lag] {
                    lag += 1
                }
                return lag
            }
            lag += 1
        }
        return nil
    }

    /// The dip's position between samples, from the parabola through it and
    /// its neighbors.
    private static func interpolate(_ values: [Float], at lag: Int) -> Double {
        let before = Double(values[lag - 1])
        let at = Double(values[lag])
        let after = Double(values[lag + 1])
        let curve = before - 2 * at + after
        guard curve != 0 else { return Double(lag) }
        return Double(lag) + (before - after) / (2 * curve)
    }
}
