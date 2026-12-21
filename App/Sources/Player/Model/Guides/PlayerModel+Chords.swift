import Foundation
import Theory

/// The song's chords in time, from the player's side.
extension PlayerModel {
    /// Finds a first draft of the chords from the song's stems, read from
    /// disk for it: the player holds its own copy, which it never shares.
    /// Edits to the chords it replaces leave `undoManager`.
    func findChords(undoManager: UndoManager?) async {
        await chordLane.findDraft(
            stems: stems, key: keyGuess, tuningOffset: song.tuningOffset?.value ?? 0,
            undoManager: undoManager)
        // The chords found weigh in the song's likely key.
        readKey()
    }

    /// Finds a first draft of the song's chords in place of those it
    /// has, a person's changes too, as they said it may.
    func findChordsReplacingChanges(undoManager: UndoManager?) async {
        await chordLane.findDraftReplacingChanges(
            stems: stems, key: keyGuess, tuningOffset: song.tuningOffset?.value ?? 0,
            undoManager: undoManager)
        readKey()
    }

    /// The song's key as heard with the Key shift: names the recording's
    /// chords and notes as they sound, in the key the Key control shows.
    var heardKey: HeardKey { HeardKey(recorded: likelyKey, shift: keyShift) }

    /// The song's chords as the person's hands play them: as heard, less
    /// the capo on their guitar and how far its tuning sits from standard,
    /// so a chord reads as the shape to play: E, not E♭, on a guitar tuned
    /// down to an E♭-standard song.
    var shapesKey: HeardKey {
        heardKey.behind(capo: yourCapo + (yourTuning.shapesOffset ?? 0))
    }

    /// A chord by the shape to play, and by what it sounds as when the
    /// two differ, with a capo or a tuning of the person's: "G (sounds A)".
    func bothNames(of chord: Chord) -> String {
        let shape = shapesKey.name(of: chord)
        let heard = heardKey.name(of: chord)
        return shape == heard ? shape : "\(shape) (sounds \(heard))"
    }

    /// "Shapes for capo 2", "Shapes for E♭ standard (half step down)", or
    /// nil when the shapes are named as heard.
    var shapesCaption: String? {
        let tuned = (yourTuning.shapesOffset ?? 0) != 0
        switch (yourCapo > 0, tuned) {
        case (false, false): return nil
        case (true, false): return "Shapes for capo \(yourCapo)"
        case (false, true): return "Shapes for \(yourTuning.name)"
        case (true, true): return "Shapes for capo \(yourCapo) in \(yourTuning.name)"
        }
    }
}
