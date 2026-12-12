import Audio
import AudioEngine
import Foundation
import Quiz

/// Plays ear-training questions on the plucked-string tone. Each question
/// gets a root picked at random when it is asked, kept for its replays, so
/// only relative pitch helps.
@MainActor
final class QuizSounds {
    private let tone: ReferenceTone
    private let sequence = SoundSequence()

    init(silent: Bool) {
        tone = ReferenceTone(silent: silent)
    }

    /// A root for a new question: low enough that an octave above stays
    /// comfortable, varied so no pitch is learned by heart.
    static func randomRoot() -> Int { Int.random(in: 50...60) }

    /// Plays `sound` on `root` (a MIDI note), stopping anything playing.
    func play(_ sound: QuizSound, root: Int) {
        sequence.play(Self.steps(of: sound, on: root, with: tone))
    }

    /// `sound` on `root`, step by step.
    private static func steps(
        of sound: QuizSound, on root: Int, with tone: ReferenceTone
    ) -> [SoundSequence.Step] {
        switch sound {
        case .melody(let notes):
            SoundSequence.Step.each(of: notes, apart: .milliseconds(450)) {
                tone.pluck(hertz: hertz(root + $0))
            }
        case .together(let notes), .strum(let notes):
            [SoundSequence.Step { tone.strum(hertz: notes.map { hertz(root + $0) }) }]
        case .chords(let chords):
            SoundSequence.Step.each(of: chords, apart: .milliseconds(1_200)) { chord in
                tone.strum(hertz: chord.map { hertz(root + $0) })
            }
        case .cadenceThenNote(let minor, let note):
            cadence(minor: minor, then: note, on: root, with: tone)
        }
    }

    /// The key's I, IV, V, I (major) or i, iv, V, i (minor) on `root`,
    /// then `note` an octave up.
    private static func cadence(
        minor: Bool, then note: Int, on root: Int, with tone: ReferenceTone
    ) -> [SoundSequence.Step] {
        let third = minor ? 3 : 4
        let chords = [[0, third, 7], [5, minor ? 8 : 9, 12], [7, 11, 14], [0, third, 7]]
        let strums = SoundSequence.Step.each(of: chords, apart: .milliseconds(750)) { chord in
            tone.strum(hertz: chord.map { hertz(root + $0) })
        }
        return strums
            + [
                SoundSequence.Step(after: .milliseconds(1_050)) {
                    tone.pluck(hertz: hertz(root + 12 + note))
                }
            ]
    }

    func stop() {
        sequence.stop()
    }

    private static func hertz(_ midi: Int) -> Double { 440 * pow(2, Double(midi - 69) / 12) }
}
