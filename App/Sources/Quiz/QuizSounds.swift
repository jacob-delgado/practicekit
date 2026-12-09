import AudioEngine
import Foundation
import Quiz

/// Plays ear-training questions on the plucked-string tone. Each question
/// gets a root picked at random when it is asked, kept for its replays, so
/// only relative pitch helps.
@MainActor
final class QuizSounds {
    private let tone: ReferenceTone
    private var playing: Task<Void, Never>?

    init(silent: Bool) {
        tone = ReferenceTone(silent: silent)
    }

    /// A root for a new question: low enough that an octave above stays
    /// comfortable, varied so no pitch is learned by heart.
    static func randomRoot() -> Int { Int.random(in: 50...60) }

    /// Plays `sound` on `root` (a MIDI note), stopping anything playing.
    func play(_ sound: QuizSound, root: Int) {
        stop()
        playing = Task { [tone] in
            switch sound {
            case .melody(let notes):
                await Self.pluck(notes.map { root + $0 }, apart: .milliseconds(450), on: tone)
            case .together(let notes), .strum(let notes):
                tone.strum(hertz: notes.map { Self.hertz(root + $0) })
            case .chords(let chords):
                await Self.strum(
                    chords.map { $0.map { root + $0 } }, apart: .milliseconds(1_200), on: tone)
            case .cadenceThenNote(let minor, let note):
                await Self.cadence(minor: minor, then: note, on: root, with: tone)
            }
        }
    }

    /// `notes` plucked one after another, `apart`.
    private static func pluck(_ notes: [Int], apart: Duration, on tone: ReferenceTone) async {
        for (index, note) in notes.enumerated() {
            if index > 0 { try? await Task.sleep(for: apart) }
            guard !Task.isCancelled else { return }
            tone.pluck(hertz: hertz(note))
        }
    }

    /// `chords` strummed one after another, `apart`.
    private static func strum(_ chords: [[Int]], apart: Duration, on tone: ReferenceTone) async {
        for (index, chord) in chords.enumerated() {
            if index > 0 { try? await Task.sleep(for: apart) }
            guard !Task.isCancelled else { return }
            tone.strum(hertz: chord.map(hertz))
        }
    }

    /// The key's I, IV, V, I (major) or i, iv, V, i (minor) on `root`,
    /// then `note` an octave up.
    private static func cadence(
        minor: Bool, then note: Int, on root: Int, with tone: ReferenceTone
    ) async {
        let third = minor ? 3 : 4
        let chords = [[0, third, 7], [5, minor ? 8 : 9, 12], [7, 11, 14], [0, third, 7]]
        await strum(chords.map { $0.map { root + $0 } }, apart: .milliseconds(750), on: tone)
        try? await Task.sleep(for: .milliseconds(1_050))
        guard !Task.isCancelled else { return }
        tone.pluck(hertz: hertz(root + 12 + note))
    }

    func stop() {
        playing?.cancel()
        playing = nil
    }

    private static func hertz(_ midi: Int) -> Double { 440 * pow(2, Double(midi - 69) / 12) }
}
