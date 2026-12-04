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
                for (index, note) in notes.enumerated() {
                    if index > 0 { try? await Task.sleep(for: .milliseconds(450)) }
                    guard !Task.isCancelled else { return }
                    tone.pluck(hertz: Self.hertz(root + note))
                }
            case .together(let notes), .strum(let notes):
                tone.strum(hertz: notes.map { Self.hertz(root + $0) })
            case .cadenceThenNote(let minor, let note):
                let third = minor ? 3 : 4
                let chords = [
                    [0, third, 7], [5, minor ? 8 : 9, 12], [7, 11, 14], [0, third, 7],
                ]
                for chord in chords {
                    guard !Task.isCancelled else { return }
                    tone.strum(hertz: chord.map { Self.hertz(root + $0) })
                    try? await Task.sleep(for: .milliseconds(750))
                }
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                tone.pluck(hertz: Self.hertz(root + 12 + note))
            }
        }
    }

    func stop() {
        playing?.cancel()
        playing = nil
    }

    private static func hertz(_ midi: Int) -> Double { 440 * pow(2, Double(midi - 69) / 12) }
}
