import Foundation

/// A drone to play over: the root, its fifth and its octave, held, made
/// from sines so no recorded audio is needed. Hearing the key's root under
/// every note trains the ear to hear each note against it.
public enum Drone {
    /// `seconds` of a drone on `rootHertz`, which loops without a seam:
    /// every partial is nudged (by at most 1/(2·seconds) Hz, under 2 cents
    /// for a guitar's range at 8 seconds) to a whole number of cycles in the
    /// loop. Peaks at 0.5, leaving room for the guitar.
    public static func samples(
        rootHertz: Double, sampleRate: Double, seconds: Double = 8
    )
        -> [Float]
    {
        let frames = Int((sampleRate * seconds).rounded())
        let loop = Double(frames) / sampleRate
        // Each voice's harmonics, softer as they rise: a warm organ-like tone.
        let voices: [(ratio: Double, gain: Double)] = [(1, 0.5), (1.5, 0.3), (2, 0.2)]
        let partials = voices.flatMap { voice in
            (1...4).map { harmonic -> (cycles: Double, gain: Double) in
                let hertz = rootHertz * voice.ratio * Double(harmonic)
                return ((hertz * loop).rounded(), voice.gain / Double(harmonic))
            }
        }
        var samples = [Float](repeating: 0, count: frames)
        for frame in 0..<frames {
            let phase = 2 * Double.pi * Double(frame) / Double(frames)
            samples[frame] = Float(
                partials.reduce(0) { sum, partial in
                    sum + partial.gain * sin(partial.cycles * phase)
                })
        }
        let peak = samples.map(abs).max() ?? 0
        return peak > 0 ? samples.map { $0 * 0.5 / peak } : samples
    }
}
