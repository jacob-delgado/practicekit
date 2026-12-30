import Foundation
import Tuner

/// Scales to hear: each up and back down, one plucked note a beat, over a
/// drone on the first's home, with the beat clicked; each starts a bar, and
/// the loop is whole bars of four. Rendered into one buffer and looped
/// sample for sample, so the notes and the click can never drift apart.
public enum ScaleDemo {
    /// The loop for `scales` (each MIDI, home first, rising to its octave)
    /// at `tempoBPM`, with A4 at `pitchOfA`, the person's: each up and back
    /// down, then rests to the end of its bar. Each note rings a beat and
    /// a half, over the next; a run's last rings on through the rests
    /// until the next run starts, as a note played would.
    public static func samples(
        scales: [[Int]], tempoBPM: Double, sampleRate: Double, pitchOfA: PitchOfA
    ) -> [Float] {
        guard let home = scales.first?.first, tempoBPM > 0 else { return [] }
        let beat = Int((sampleRate * 60 / tempoBPM).rounded())
        let played = scales.flatMap { notes -> [(midi: Int, frames: Int)?] in
            let upAndDown = notes + notes.reversed().dropFirst()
            let rests = (4 - upAndDown.count % 4) % 4
            let rung = upAndDown.indices.map { index in
                (upAndDown[index], index == upAndDown.count - 1 ? beat * (1 + rests) : beat * 3 / 2)
            }
            return rung.map(Optional.some) + Array(repeating: nil, count: rests)
        }
        let beats = played.count
        var mix = Drone.samples(
            rootHertz: pitchOfA.hertz(ofMIDI: home - 12), sampleRate: sampleRate,
            seconds: Double(beats * beat) / sampleRate
        )
        .map { $0 * 0.35 }
        for (index, note) in played.enumerated() {
            guard let note else { continue }
            Synth.add(
                PluckedString.samples(
                    hertz: pitchOfA.hertz(ofMIDI: note.midi), sampleRate: sampleRate,
                    frames: note.frames, seed: index),
                into: &mix, at: index * beat, level: 0.8)
        }
        Synth.addClicks(into: &mix, beats: beats, beat: beat, sampleRate: sampleRate)
        return Synth.limited(mix)
    }
}
