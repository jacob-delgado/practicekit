import Foundation
import Theory

/// The song's chords in time, from the player's side.
extension PlayerModel {
    /// Finds a first draft of the chords from the song's stems, read from
    /// disk for it: the player holds its own copy, which it never shares.
    func findChords() async {
        guard let stems = song.stems else { return }
        await chordLane.findDraft(
            stems: stems, key: keyGuess, tuningOffset: song.info.tuningOffset?.value ?? 0)
        // The chords found weigh in the song's likely key.
        readKey()
    }

    /// The song's key as heard with the Key shift: names the recording's
    /// chords and notes as they sound, in the key the Key control shows.
    var heardKey: HeardKey { HeardKey(recorded: likelyKey, shift: keyShift) }

    /// The song's chords as the person's hands play them: as heard, less
    /// the capo on their guitar, so a chord reads as the shape to play.
    var shapesKey: HeardKey { heardKey.behind(capo: yourCapo) }
}
