import Accelerate
import Audio

/// Magnitude spectra of a mono signal in Hann-windowed frames.
struct Spectrogram {
    /// One magnitude spectrum per frame; bin `k` is `k * sampleRate / fftSize` Hz.
    let frames: [[Float]]
    let sampleRate: Double
    let fftSize: Int
    let hop: Int

    init?(mono samples: [Float], sampleRate: Double, fftSize: Int, hop: Int) {
        guard samples.count >= fftSize else { return nil }
        let transform: vDSP.DiscreteFourierTransform<Float>
        do {
            transform = try vDSP.DiscreteFourierTransform(
                count: fftSize, direction: .forward, transformType: .complexComplex,
                ofType: Float.self)
        } catch {
            return nil  // A size the transform can't take gives none, as too short a sound does.
        }
        let window = vDSP.window(
            ofType: Float.self, usingSequence: .hanningDenormalized, count: fftSize,
            isHalfWindow: false)
        let zeros = [Float](repeating: 0, count: fftSize)
        frames = stride(from: 0, through: samples.count - fftSize, by: hop).map { start in
            let windowed = vDSP.multiply(window, samples[start..<start + fftSize])
            let (real, imaginary) = transform.transform(real: windowed, imaginary: zeros)
            let bins = fftSize / 2
            return vForce.sqrt(
                vDSP.add(vDSP.square(real[0..<bins]), vDSP.square(imaginary[0..<bins])))
        }
        self.sampleRate = sampleRate
        self.fftSize = fftSize
        self.hop = hop
    }

    /// The frequency in Hz of a (possibly fractional) bin.
    func frequency(ofBin bin: Double) -> Double {
        bin * sampleRate / Double(fftSize)
    }

    /// The bin nearest a frequency in Hz.
    func bin(ofFrequency frequency: Double) -> Int {
        Int((frequency * Double(fftSize) / sampleRate).rounded())
    }
}

extension AudioSamples {
    /// The channels averaged into one.
    var mono: [Float] {
        guard let first = channels.first else { return [] }
        let sum = channels.dropFirst().reduce(first) { vDSP.add($0, $1) }
        return vDSP.divide(sum, Float(channels.count))
    }
}
