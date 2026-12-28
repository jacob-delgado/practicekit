import Foundation

/// The sounds backing loops are made of, synthesized so no recorded audio
/// is needed, and mixed into one buffer so they keep time sample for sample.
enum Synth {
    /// A MIDI note's frequency at A = 440 Hz.
    static func hertz(_ midi: Int) -> Double { 440 * pow(2, Double(midi - 69) / 12) }

    /// Adds `sound` at `level` into `mix` from frame `start`, cut at its end.
    static func add(_ sound: [Float], into mix: inout [Float], at start: Int, level: Float) {
        for (offset, sample) in sound.enumerated() where start + offset < mix.count {
            mix[start + offset] += sample * level
        }
    }

    /// Scales `mix` down to peak at 0.9 if it is louder.
    static func limited(_ mix: [Float]) -> [Float] {
        let peak = mix.map(abs).max() ?? 0
        return peak > 0.9 ? mix.map { $0 * 0.9 / peak } : mix
    }

    /// A plucked string (``PluckedString``), its noise seeded so a loop
    /// sounds the same each time it is made.
    static func pluck(hertz: Double, sampleRate: Double, frames: Int, seed: Int) -> [Float] {
        PluckedString.samples(hertz: hertz, sampleRate: sampleRate, frames: frames, seed: seed)
    }

    /// 20 ms of a sine dying away: higher on the bar's first beat.
    static func click(accent: Bool, sampleRate: Double) -> [Float] {
        let hertz = accent ? 1_500.0 : 1_000.0
        return (0..<Int(sampleRate * 0.02)).map { frame in
            let time = Double(frame) / sampleRate
            return Float(sin(2 * Double.pi * hertz * time) * exp(-time * 250))
        }
    }

    /// Adds a click on each of `beats` beats `beat` frames apart, the first
    /// of each bar of four accented.
    static func addClicks(into mix: inout [Float], beats: Int, beat: Int, sampleRate: Double) {
        for index in 0..<beats {
            add(
                click(accent: index % 4 == 0, sampleRate: sampleRate), into: &mix, at: index * beat,
                level: 0.3)
        }
    }
}
