import Accelerate

/// Log-magnitude spectrogram (dB) with a Hann window, bins up to `maxHz`.
struct Spectrogram {
    static let fftSize = 2048
    static let hop = 512
    let frames: [[Float]]

    init(_ signal: [Float], sampleRate: Double, maxHz: Double = 16_000) {
        let size = Self.fftSize
        let maxBin = min(size / 2, Int(maxHz / sampleRate * Double(size)))
        let window = vDSP.window(
            ofType: Float.self, usingSequence: .hanningDenormalized, count: size,
            isHalfWindow: false)
        guard
            let dft = try? vDSP.DiscreteFourierTransform(
                count: size, direction: .forward, transformType: .complexComplex,
                ofType: Float.self)
        else {
            frames = []
            return
        }
        let zeros = [Float](repeating: 0, count: size)
        var result: [[Float]] = []
        var start = 0
        while start + size <= signal.count {
            let frame = vDSP.multiply(window, signal[start..<start + size])
            let (real, imaginary) = dft.transform(real: frame, imaginary: zeros)
            let power = vDSP.add(
                vDSP.square(real[1...maxBin]), vDSP.square(imaginary[1...maxBin]))
            result.append(power.map { 10 * log10($0 + 1e-10) })
            start += Self.hop
        }
        frames = result
    }

    /// Half-wave rectified spectral flux: one onset-strength value per frame.
    var flux: [Float] {
        guard frames.count > 1 else { return [] }
        return [0]
            + (1..<frames.count).map { index in
                zip(frames[index], frames[index - 1]).reduce(0) { $0 + max(0, $1.0 - $1.1) }
            }
    }
}

enum Metrics {
    struct RoundTrip {
        let logSpectralDistance: Float
        let fluxCorrelation: Float
        let driftMilliseconds: Float
    }

    static func pearson(_ lhs: [Float], _ rhs: [Float]) -> Float {
        let count = min(lhs.count, rhs.count)
        guard count > 1 else { return 0 }
        let left = Array(lhs.prefix(count)), right = Array(rhs.prefix(count))
        let meanLeft = vDSP.mean(left), meanRight = vDSP.mean(right)
        let centeredLeft = vDSP.add(-meanLeft, left), centeredRight = vDSP.add(-meanRight, right)
        let denominator = sqrt(
            vDSP.sumOfSquares(centeredLeft) * vDSP.sumOfSquares(centeredRight))
        return denominator > 0 ? vDSP.dot(centeredLeft, centeredRight) / denominator : 0
    }

    /// Lag (in samples) by which `test` trails `reference`.
    static func lag(of test: [Float], against reference: [Float], sampleRate: Double) -> Int {
        let referenceFlux = Spectrogram(reference, sampleRate: sampleRate).flux
        let testFlux = Spectrogram(test, sampleRate: sampleRate).flux
        let coarse = (-40...40).max { lhs, rhs in
            envelopeScore(referenceFlux, testFlux, lag: lhs)
                < envelopeScore(referenceFlux, testFlux, lag: rhs)
        } ?? 0
        return refine(test, reference, around: coarse * Spectrogram.hop, sampleRate: sampleRate)
    }

    private static func envelopeScore(_ reference: [Float], _ test: [Float], lag: Int) -> Float {
        lag >= 0
            ? pearson(reference, Array(test.dropFirst(lag)))
            : pearson(Array(reference.dropFirst(-lag)), test)
    }

    private static func refine(
        _ test: [Float], _ reference: [Float], around center: Int, sampleRate: Double
    ) -> Int {
        let windowStart = reference.count / 4
        let length = min(Int(4 * sampleRate), reference.count / 2)
        return bestLag(
            test, Array(reference[windowStart..<windowStart + length]), at: windowStart,
            around: center, radius: Spectrogram.hop)
    }

    private static func bestLag(
        _ test: [Float], _ segment: [Float], at start: Int, around center: Int, radius: Int
    ) -> Int {
        ((center - radius)...(center + radius)).max { lhs, rhs in
            dotAt(test, segment, start: start + lhs) < dotAt(test, segment, start: start + rhs)
        } ?? center
    }

    private static func dotAt(_ signal: [Float], _ segment: [Float], start: Int) -> Float {
        guard start >= 0, start + segment.count <= signal.count else { return -.infinity }
        return vDSP.dot(Array(signal[start..<start + segment.count]), segment)
    }

    /// Aligns each 2 s segment separately (round trips can drift), then reports
    /// medians across segments plus the drift (spread of per-segment lags).
    static func roundTrip(reference: [Float], test: [Float], sampleRate: Double) -> RoundTrip {
        let global = lag(of: test, against: reference, sampleRate: sampleRate)
        let length = Int(2 * sampleRate)
        var distances: [Float] = [], correlations: [Float] = [], lags: [Int] = []
        var start = Int(0.5 * sampleRate)
        while start + length + Int(0.5 * sampleRate) <= reference.count {
            let segment = Array(reference[start..<start + length])
            let shift = bestLag(test, segment, at: start, around: global, radius: 4096)
            let testStart = start + shift
            if testStart >= 0, testStart + length <= test.count {
                let aligned = Array(test[testStart..<testStart + length])
                distances.append(logSpectralDistance(segment, aligned, sampleRate: sampleRate))
                correlations.append(
                    pearson(
                        Spectrogram(segment, sampleRate: sampleRate).flux,
                        Spectrogram(aligned, sampleRate: sampleRate).flux))
                lags.append(shift)
            }
            start += length
        }
        let drift = Float((lags.max() ?? 0) - (lags.min() ?? 0)) / Float(sampleRate) * 1000
        return RoundTrip(
            logSpectralDistance: median(distances), fluxCorrelation: median(correlations),
            driftMilliseconds: drift)
    }

    static func median(_ values: [Float]) -> Float {
        let sorted = values.sorted()
        return sorted.isEmpty ? 0 : sorted[sorted.count / 2]
    }

    /// Long-term average spectrum deviation (dB): does the render keep the
    /// original's timbre? For a pitch shift, the original's spectrum is
    /// frequency-scaled by the shift ratio before comparing.
    static func timbreDeviation(
        original: [Float], render: [Float], semitones: Double, sampleRate: Double
    ) -> Float {
        let reference = averageSpectrum(original, sampleRate: sampleRate)
        let rendered = averageSpectrum(render, sampleRate: sampleRate)
        let ratio = Float(pow(2, semitones / 12))
        var squares: [Float] = []
        for bin in 8..<rendered.count {
            let source = Float(bin + 1) / ratio - 1
            let lower = Int(source)
            guard lower >= 0, lower + 1 < reference.count else { continue }
            let fraction = source - Float(lower)
            let expected = reference[lower] * (1 - fraction) + reference[lower + 1] * fraction
            squares.append((rendered[bin] - expected) * (rendered[bin] - expected))
        }
        return squares.isEmpty ? 0 : sqrt(vDSP.mean(squares))
    }

    private static func averageSpectrum(_ signal: [Float], sampleRate: Double) -> [Float] {
        let frames = Spectrogram(signal, sampleRate: sampleRate).frames
        guard let first = frames.first else { return [] }
        var power = [Float](repeating: 0, count: first.count)
        for frame in frames {
            power = vDSP.add(power, frame.map { pow(10, $0 / 10) })
        }
        let mean = power.map { 10 * log10($0 / Float(frames.count) + 1e-10) }
        let level = vDSP.mean(mean)
        return mean.map { $0 - level }
    }

    static func logSpectralDistance(_ lhs: [Float], _ rhs: [Float], sampleRate: Double) -> Float {
        let left = Spectrogram(lhs, sampleRate: sampleRate).frames
        let right = Spectrogram(rhs, sampleRate: sampleRate).frames
        let loudest = left.map { $0.max() ?? -100 }.max() ?? 0
        let distances = zip(left, right).compactMap { frame -> Float? in
            guard (frame.0.max() ?? -100) > loudest - 60 else { return nil }
            return sqrt(vDSP.meanSquare(vDSP.subtract(frame.0, frame.1)))
        }
        return distances.isEmpty ? 0 : vDSP.mean(distances)
    }

    /// Transient sharpness: 95th-percentile / median of spectral flux.
    static func onsetCrest(_ signal: [Float], sampleRate: Double) -> Float {
        let flux = Spectrogram(signal, sampleRate: sampleRate).flux.sorted()
        guard flux.count > 20 else { return 0 }
        let median = flux[flux.count / 2]
        return median > 0 ? flux[flux.count * 95 / 100] / median : 0
    }
}
