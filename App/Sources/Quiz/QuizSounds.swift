import Audio
import AudioEngine
import Foundation
import Quiz
import Tuner

/// Plays ear-training questions on the plucked-string tone. Each question
/// gets a root picked at random when it is asked, kept for its replays, so
/// only relative pitch helps.
@MainActor
final class QuizSounds {
    private let tone: ReferenceTone
    private let sequence = SoundSequence()
    /// The person practicing's pitch of A, read as each question sounds.
    private let readPitchOfA: @MainActor () -> PitchOfA

    /// Plays at the A `pitchOfA` reads, silent `silent`.
    init(silent: Bool, pitchOfA: @escaping @MainActor () -> PitchOfA) {
        tone = ReferenceTone(silent: silent)
        readPitchOfA = pitchOfA
    }

    /// A root for a new question: low enough that an octave above stays
    /// comfortable, varied so no pitch is learned by heart.
    static func randomRoot() -> Int { Int.random(in: 50...60) }

    /// Plays `sound` on `root` (a MIDI note), stopping anything playing,
    /// at the person's pitch of A.
    func play(_ sound: QuizSound, root: Int) {
        let voice = Voice(tone: tone, pitchOfA: readPitchOfA())
        sequence.play(Self.steps(of: sound, on: root, with: voice))
    }

    /// The tone, and the pitch of A it plays the question's notes at.
    private struct Voice {
        let tone: ReferenceTone
        let pitchOfA: PitchOfA

        @MainActor func pluck(_ note: Int) { tone.pluck(note, at: pitchOfA) }
        @MainActor func strum(_ notes: [Int]) { tone.strum(notes, at: pitchOfA) }
    }

    /// `sound` on `root`, step by step.
    private static func steps(
        of sound: QuizSound, on root: Int, with voice: Voice
    ) -> [SoundSequence.Step] {
        switch sound {
        case .melody(let notes):
            SoundSequence.Step.each(of: notes, apart: .milliseconds(450)) {
                voice.pluck(root + $0)
            }
        case .together(let notes), .strum(let notes):
            [SoundSequence.Step { voice.strum(notes.map { root + $0 }) }]
        case .chords(let chords):
            SoundSequence.Step.each(of: chords, apart: .milliseconds(1_200)) { chord in
                voice.strum(chord.map { root + $0 })
            }
        case .cadenceThenNote(let minor, let note):
            cadence(minor: minor, then: note, on: root, with: voice)
        }
    }

    /// The key's I, IV, V, I (major) or i, iv, V, i (minor) on `root`,
    /// then `note` an octave up.
    private static func cadence(
        minor: Bool, then note: Int, on root: Int, with voice: Voice
    ) -> [SoundSequence.Step] {
        let third = minor ? 3 : 4
        let chords = [[0, third, 7], [5, minor ? 8 : 9, 12], [7, 11, 14], [0, third, 7]]
        let strums = SoundSequence.Step.each(of: chords, apart: .milliseconds(750)) { chord in
            voice.strum(chord.map { root + $0 })
        }
        return strums
            + [
                SoundSequence.Step(after: .milliseconds(1_050)) {
                    voice.pluck(root + 12 + note)
                }
            ]
    }

    func stop() {
        sequence.stop()
    }
}
