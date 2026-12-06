import Foundation

/// Scales to hear: each up and back down, one plucked note a beat, over a
/// drone on the first's home, with the beat clicked; each starts a bar, and
/// the loop is whole bars of four. Rendered into one buffer and looped
/// sample for sample, so the notes and the click can never drift apart.
public enum ScaleDemo {
    /// The loop for `scales` (each MIDI, home first, rising to its octave)
    /// at `tempoBPM`: each up and back down, then rests to the end of its bar.
    public static func samples(scales: [[Int]], tempoBPM: Double, sampleRate: Double) -> [Float] {
        guard let home = scales.first?.first, tempoBPM > 0 else { return [] }
        let played = scales.flatMap { notes -> [Int?] in
            let upAndDown = notes + notes.reversed().dropFirst()
            let rests = (4 - upAndDown.count % 4) % 4
            return upAndDown.map(Optional.some) + Array(repeating: nil, count: rests)
        }
        let beats = played.count
        let beat = Int((sampleRate * 60 / tempoBPM).rounded())
        var mix = Drone.samples(
            rootHertz: hertz(home - 12), sampleRate: sampleRate,
            seconds: Double(beats * beat) / sampleRate
        )
        .map { $0 * 0.35 }
        for (index, note) in played.enumerated() {
            guard let note else { continue }
            add(
                pluck(
                    hertz: hertz(note), sampleRate: sampleRate, frames: beat * 3 / 2, seed: index),
                into: &mix, at: index * beat, level: 0.8)
        }
        for index in 0..<beats {
            add(
                click(accent: index % 4 == 0, sampleRate: sampleRate), into: &mix, at: index * beat,
                level: 0.3)
        }
        let peak = mix.map(abs).max() ?? 0
        return peak > 0.9 ? mix.map { $0 * 0.9 / peak } : mix
    }

    private static func hertz(_ midi: Int) -> Double { 440 * pow(2, Double(midi - 69) / 12) }

    private static func add(_ sound: [Float], into mix: inout [Float], at start: Int, level: Float)
    {
        for (offset, sample) in sound.enumerated() where start + offset < mix.count {
            mix[start + offset] += sample * level
        }
    }

    /// A plucked string (Karplus-Strong), its noise seeded so a loop sounds
    /// the same each time it is made.
    private static func pluck(hertz: Double, sampleRate: Double, frames: Int, seed: Int) -> [Float]
    {
        let period = max(2, Int((sampleRate / hertz).rounded()))
        var state = UInt64(seed) &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        var ring = (0..<period).map { _ -> Float in
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Float((state >> 40) & 0xFFFF) / 65_535 - 0.5
        }
        var samples = [Float](repeating: 0, count: frames)
        for frame in 0..<frames {
            let index = frame % period
            let sample = ring[index]
            samples[frame] = sample
            ring[index] = 0.996 * 0.5 * (sample + ring[(index + 1) % period])
        }
        return samples
    }

    /// 20 ms of a sine dying away: higher on the bar's first beat.
    private static func click(accent: Bool, sampleRate: Double) -> [Float] {
        let hertz = accent ? 1_500.0 : 1_000.0
        return (0..<Int(sampleRate * 0.02)).map { frame in
            let time = Double(frame) / sampleRate
            return Float(sin(2 * Double.pi * hertz * time) * exp(-time * 250))
        }
    }
}
