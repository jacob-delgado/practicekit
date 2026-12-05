import Foundation
import Theory

/// The song's chords in time, from the player's side.
extension PlayerModel {
    /// Finds a first draft of the chords from the stems the player holds.
    func findChords() async {
        await chordLane.findDraft(
            stems: stemAudio, key: keyGuess, tuningOffset: song.info.tuningOffset?.value ?? 0)
    }

    /// A chord's symbol as the song's key spells it: "B♭" in F, not "A♯".
    func chordName(_ chord: Chord) -> String {
        guard let key = keyGuess else { return chord.symbol }
        return Key(PitchClass(key.tonic + (key.isMinor ? 3 : 0))).symbol(chord)
    }
}
