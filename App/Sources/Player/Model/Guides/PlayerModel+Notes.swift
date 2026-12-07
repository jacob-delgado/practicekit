import Analysis
import Audio
import Foundation
import Library
import Theory

/// The notes heard in one part over time, for working out a riff by ear.
extension PlayerModel {
    /// The parts whose notes can show: the drums have none.
    static let pitchedStems: [Stem] = [.other, .bass, .vocals]

    /// The notes of the part chosen, once found.
    var noteRoll: NoteRoll? { noteRolls[notesStem] }

    /// The seconds the notes show: the waveform's window when zoomed in,
    /// otherwise twelve seconds following the play position.
    var notesWindow: ClosedRange<Double> {
        if let window = window(around: positionSeconds) { return window }
        let width = min(12, max(durationSeconds, 1))
        let start = min(max(0, positionSeconds - width / 4), max(durationSeconds - width, 0))
        return start...(start + width)
    }

    /// A recorded note's name as it's heard with the key shifted, and as
    /// that key spells it: "F♯3" in D, "G♭3" in D♭.
    func noteName(_ midi: Int) -> String {
        spelled(midi + keyShift, inSongKeyShiftedBy: keyShift)
    }

    /// A guitar string's note as tuned, which the key shift leaves alone:
    /// it moves the song, not the strings.
    func stringNoteName(_ midi: Int) -> String {
        spelled(midi, inSongKeyShiftedBy: 0)
    }

    private func spelled(_ midi: Int, inSongKeyShiftedBy shift: Int) -> String {
        let flats = keyGuess.map { key in
            Key(PitchClass(key.tonic + shift + (key.isMinor ? 3 : 0))).usesFlats
        }
        return PitchClass(midi).name(flats: flats ?? false) + "\(midi / 12 - 1)"
    }

    /// Finds the notes of the part chosen, off the main actor, the first
    /// time they're asked for.
    func findNotes() {
        let stem = notesStem
        guard showsNotes, noteRolls[stem] == nil, !findingNotes.contains(stem),
            let stems = song.stems
        else { return }
        findingNotes.insert(stem)
        noteProblems[stem] = nil
        let offset = song.info.tuningOffset?.value ?? 0
        let voices = stem == .other ? 4 : 1
        // Read from disk for this: the player holds its own copy of the
        // song, which it never shares.
        Task {
            do {
                noteRolls[stem] = try await Task.detached(priority: .userInitiated) {
                    let audio = try AudioFile.load(stems.url(for: stem))
                    return NoteRoll.analyze(audio, voices: voices, tuningOffset: offset)
                }.value
            } catch {
                noteProblems[stem] = "This part's sound couldn't be read to find its notes."
            }
            findingNotes.remove(stem)
        }
    }
}
