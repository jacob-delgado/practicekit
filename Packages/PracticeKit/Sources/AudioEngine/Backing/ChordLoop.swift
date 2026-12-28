import Foundation
import Tuner

/// Backing chords to play a scale over: each chord strummed on beats 1 and
/// 3 over a bass note on 1, with the beat clicked and, if asked, a drone,
/// as one loop of its chords' bars. Rendered into one buffer and looped
/// sample for sample, so the chords and the click can never drift apart.
public enum ChordLoop {
    /// One chord of the loop.
    public struct Chord: Hashable, Sendable {
        /// Its notes as MIDI, rising.
        public let tonesMIDI: [Int]
        /// The bass note under it, as MIDI.
        public let bassMIDI: Int
        /// Bars it is held, in 4/4.
        public let bars: Int

        /// A chord of `tonesMIDI` over `bassMIDI`, held for `bars` bars.
        public init(tonesMIDI: [Int], bassMIDI: Int, bars: Int) {
            self.tonesMIDI = tonesMIDI
            self.bassMIDI = bassMIDI
            self.bars = bars
        }
    }

    /// Which of `chords` sounds `frame` frames into their loop at
    /// `tempoBPM`, as ``samples(chords:tempoBPM:sampleRate:droneMIDI:pitchOfA:)``
    /// lays them out; nil for no chords.
    public static func index(
        atFrame frame: Int, in chords: [Chord], tempoBPM: Double, sampleRate: Double
    ) -> Int? {
        guard tempoBPM > 0, !chords.isEmpty else { return nil }
        let bar = Int((sampleRate * 60 / tempoBPM).rounded()) * 4
        let loop = chords.map(\.bars).reduce(0, +) * bar
        guard loop > 0 else { return nil }
        var start = 0
        let into = frame % loop
        for (index, chord) in chords.enumerated() {
            start += chord.bars * bar
            if into < start { return index }
        }
        return nil
    }

    /// The loop of `chords` at `tempoBPM`, over a drone on `droneMIDI` when
    /// given, with A4 at `pitchOfA`, the person's.
    public static func samples(
        chords: [Chord], tempoBPM: Double, sampleRate: Double, droneMIDI: Int? = nil,
        pitchOfA: PitchOfA
    ) -> [Float] {
        guard tempoBPM > 0, !chords.isEmpty else { return [] }
        let beat = Int((sampleRate * 60 / tempoBPM).rounded())
        let beats = chords.map(\.bars).reduce(0, +) * 4
        var mix =
            droneMIDI.map {
                Drone.samples(
                    rootHertz: pitchOfA.hertz(ofMIDI: $0), sampleRate: sampleRate,
                    seconds: Double(beats * beat) / sampleRate
                )
                .map { $0 * 0.35 }
            } ?? [Float](repeating: 0, count: beats * beat)
        var start = 0
        for chord in chords {
            for bar in 0..<chord.bars {
                let downbeat = start + bar * 4
                Synth.add(
                    PluckedString.samples(
                        hertz: pitchOfA.hertz(ofMIDI: chord.bassMIDI), sampleRate: sampleRate,
                        frames: beat * 4,
                        seed: downbeat),
                    into: &mix, at: downbeat * beat, level: 0.6)
                for strum in [downbeat, downbeat + 2] {
                    Synth.add(
                        self.strum(
                            chord.tonesMIDI.map(pitchOfA.hertz(ofMIDI:)), sampleRate: sampleRate,
                            frames: beat * 2, seed: strum),
                        into: &mix, at: strum * beat, level: 0.5)
                }
            }
            start += chord.bars * 4
        }
        Synth.addClicks(into: &mix, beats: beats, beat: beat, sampleRate: sampleRate)
        return Synth.limited(mix)
    }

    /// The chord's strings, at `hertz`, plucked 15 ms apart, low to high.
    private static func strum(
        _ hertz: [Double], sampleRate: Double, frames: Int, seed: Int
    ) -> [Float] {
        let spread = Int(sampleRate * 0.015)
        var mix = [Float](repeating: 0, count: frames)
        for (index, tone) in hertz.enumerated() {
            Synth.add(
                PluckedString.samples(
                    hertz: tone, sampleRate: sampleRate,
                    frames: frames - index * spread,
                    seed: seed * 8 + index),
                into: &mix, at: index * spread, level: 1 / Float(hertz.count).squareRoot())
        }
        return mix
    }
}
