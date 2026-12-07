import Accelerate
import Audio
import Foundation

/// The strongest pitches in a recording over time, as notes on a piano
/// roll: for working out a riff by ear. Each semitone from D1 to E6 is
/// scored by its first five harmonics together (harmonic summation), so a
/// low note whose fundamental is weak still shows, and a stronger note's
/// octave and twelfth aren't mistaken for notes of their own.
public struct NoteRoll: Equatable, Sendable {
    /// One note heard.
    public struct Note: Equatable, Sendable {
        /// The MIDI note number: 60 is middle C.
        public let midi: Int
        /// When it starts and ends, in seconds.
        public let start: Double
        /// When it ends.
        public let end: Double
        /// How strong it was against the loudest moment, 0 to 1.
        public let strength: Float

        /// A note `midi` from `start` to `end`.
        public init(midi: Int, start: Double, end: Double, strength: Float) {
            self.midi = midi
            self.start = start
            self.end = end
            self.strength = strength
        }
    }

    /// The notes, by start time.
    public let notes: [Note]

    /// A roll of `notes` in any order, kept by start time as
    /// ``analyze(_:voices:tuningOffset:)`` returns them.
    public init(notes: [Note]) {
        self.notes = notes.sorted { $0.start < $1.start }
    }

    /// The notes sounding at `time`.
    public func notes(at time: Double) -> [Note] {
        notes.filter { $0.start <= time && time < $0.end }
    }

    /// The lowest and highest notes found, or nil when none were.
    public var range: ClosedRange<Int>? {
        guard let low = notes.map(\.midi).min(), let high = notes.map(\.midi).max() else {
            return nil
        }
        return low...high
    }

    /// The range analyzed: D1 (a bass's low E tuned down a step) to E6,
    /// which covers bass, guitar in any common tuning, and voice.
    public static let lowest = 26
    /// The highest note looked for.
    public static let highest = 88

    private static let fftSize = 8192
    private static let hop = 1024
    private static let harmonics = 5

    /// The notes in `audio`, at most `voices` at once. `tuningOffset` is how
    /// far the recording sits from A440, in semitones, so a band tuned a
    /// little flat still reads as the notes they played.
    public static func analyze(
        _ audio: AudioSamples, voices: Int = 4, tuningOffset: Double = 0
    ) -> NoteRoll {
        guard
            let spectrogram = Spectrogram(
                mono: audio.mono, sampleRate: audio.sampleRate, fftSize: fftSize, hop: hop)
        else { return NoteRoll(notes: []) }
        let salience = spectrogram.frames.map { score($0, spectrogram, tuningOffset) }
        let loudest = salience.map { $0.map(\.total).max() ?? 0 }.max() ?? 0
        guard loudest > 0 else { return NoteRoll(notes: []) }
        let picked = salience.map { pick($0, voices: voices, floor: loudest * 0.08) }
        let seconds = Double(hop) / audio.sampleRate
        // A frame's time is the middle of its window.
        let offset = Double(fftSize) / 2 / audio.sampleRate - seconds / 2
        return NoteRoll(
            notes: join(picked, loudest: loudest, seconds: seconds, offset: max(offset, 0)))
    }

    /// A semitone's score in one frame: all its harmonics, and its odd
    /// ones (1st, 3rd, 5th) apart from its even ones.
    private struct Salience {
        var total: Float = 0
        var odd: Float = 0
        var even: Float = 0
        /// The fundamental's own peak, and the strongest partial's.
        var fundamental: Float = 0
        var strongestPartial: Float = 0

        /// Whether the note has energy of its own. A note an octave below a
        /// real one shares only its even harmonics with it, and a phantom
        /// root under a chord has its upper partials from the chord's notes
        /// but nothing at its fundamental; a real low string, however weak
        /// its fundamental, has some.
        var isItsOwn: Bool {
            odd >= even * 0.25 && fundamental >= strongestPartial * 0.08
        }
    }

    /// Each semitone's score in one frame: its harmonics' peaks, weighted
    /// 1, 1/2, 1/3….
    private static func score(
        _ magnitudes: [Float], _ spectrogram: Spectrogram, _ tuningOffset: Double
    ) -> [Salience] {
        (lowest...highest).map { midi in
            let pitch = 440 * pow(2, (Double(midi - 69) + tuningOffset) / 12)
            var salience = Salience()
            for harmonic in 1...harmonics {
                let found = peak(near: pitch * Double(harmonic), magnitudes, spectrogram)
                if harmonic == 1 { salience.fundamental = found }
                salience.strongestPartial = max(salience.strongestPartial, found)
                let part = found / Float(harmonic)
                salience.total += part
                if harmonic.isMultiple(of: 2) {
                    salience.even += part
                } else {
                    salience.odd += part
                }
            }
            return salience
        }
    }

    /// The largest magnitude within a quarter tone of `frequency`.
    private static func peak(
        near frequency: Double, _ magnitudes: [Float], _ spectrogram: Spectrogram
    ) -> Float {
        let low = spectrogram.bin(ofFrequency: frequency * pow(2, -0.5 / 12))
        let high = spectrogram.bin(ofFrequency: frequency * pow(2, 0.5 / 12))
        guard low < magnitudes.count else { return 0 }
        return magnitudes[max(low, 0)...min(max(high, low), magnitudes.count - 1)].max() ?? 0
    }

    /// The strongest `voices` local peaks above `floor` and above a third of
    /// the frame's strongest that have energy of their own, skipping the
    /// octave, twelfth and double octave of a lower note found, which are
    /// its harmonics, unless they are much stronger than it.
    private static func pick(_ scores: [Salience], voices: Int, floor: Float) -> [Int: Float] {
        let totals = scores.map(\.total)
        let threshold = max(floor, (totals.max() ?? 0) / 3)
        let candidates = Set(
            totals.indices.filter { index in
                totals[index] >= threshold && scores[index].isItsOwn
                    && (index == 0 || totals[index] > totals[index - 1])
                    && (index == totals.count - 1 || totals[index] >= totals[index + 1])
            })
        var chosen: [Int: Float] = [:]
        for index in candidates.sorted(by: { totals[$0] > totals[$1] }) {
            guard chosen.count < voices else { break }
            let isHarmonic = [12, 19, 24].contains { interval in
                candidates.contains(index - interval)
                    && totals[index] < totals[index - interval] * 1.5
            }
            if !isHarmonic { chosen[index] = totals[index] }
        }
        return Dictionary(uniqueKeysWithValues: chosen.map { (lowest + $0.key, $0.value) })
    }

    /// A note being followed across frames.
    private struct Run {
        let first: Int
        var last: Int
        var peak: Float
    }

    /// Joins frames into notes: a note runs while its pitch keeps being
    /// picked, over a one-frame gap, and lasts at least two frames.
    private static func join(
        _ frames: [[Int: Float]], loudest: Float, seconds: Double, offset: Double
    ) -> [Note] {
        var open: [Int: Run] = [:]
        var notes: [Note] = []
        func close(_ midi: Int, _ run: Run) {
            guard run.last - run.first >= 1 else { return }
            notes.append(
                Note(
                    midi: midi, start: offset + Double(run.first) * seconds,
                    end: offset + Double(run.last + 1) * seconds,
                    strength: min(run.peak / loudest, 1)))
        }
        for (index, frame) in frames.enumerated() {
            for (midi, strength) in frame {
                if var run = open[midi] {
                    run.last = index
                    run.peak = max(run.peak, strength)
                    open[midi] = run
                } else {
                    open[midi] = Run(first: index, last: index, peak: strength)
                }
            }
            for (midi, run) in open where run.last < index - 1 {
                close(midi, run)
                open[midi] = nil
            }
        }
        for (midi, run) in open { close(midi, run) }
        return notes.sorted { ($0.start, $0.midi) < ($1.start, $1.midi) }
    }
}
